param (
    [Parameter(Mandatory = $true)]
    [string]$File1,

    [Parameter(Mandatory = $true)]
    [string]$File2,

    [Parameter(Mandatory = $true)]
    [string]$KeyHeaders,

    [Parameter(Mandatory = $false)]
    [string]$CompareHeaders = "",

    [Parameter(Mandatory = $false)]
    [switch]$Markdown,

    [Parameter(Mandatory = $false)]
    [string]$OutputFile = ""
)

# ============================================================================
# Helper Functions
# ============================================================================

<#
.SYNOPSIS
Parses comma-separated header string into array of trimmed header names.
#>
function Parse-Headers {
    param(
        [string]$HeaderString,
        [string[]]$ValidHeaders
    )
    
    if ([string]::IsNullOrWhiteSpace($HeaderString)) {
        return @()
    }
    
    $parsed = $HeaderString -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    
    # Validate headers exist
    foreach ($header in $parsed) {
        if ($header -notin $ValidHeaders) {
            throw "Header '$header' not found in CSV file"
        }
    }
    
    return $parsed
}

<#
.SYNOPSIS
Builds composite key from a row and list of key header names.
#>
function Get-CompositeKey {
    param(
        [PSObject]$Row,
        [string[]]$KeyHeaders
    )
    
    return ($KeyHeaders | ForEach-Object { $Row.$_ }) -join "|"
}

<#
.SYNOPSIS
Compares two row values case-insensitively.
#>
function Compare-RowValues {
    param(
        [string]$Value1,
        [string]$Value2
    )
    
    return [string]::Compare($Value1, $Value2, [System.StringComparison]::OrdinalIgnoreCase) -eq 0
}

<#
.SYNOPSIS
Determines if row has modified values in specified headers.
#>
function Test-RowModified {
    param(
        [PSObject]$Row1,
        [PSObject]$Row2,
        [string[]]$HeadersToCompare
    )
    
    foreach ($header in $HeadersToCompare) {
        if (-not (Compare-RowValues $Row1.$header $Row2.$header)) {
            return $true
        }
    }
    
    return $false
}

<#
.SYNOPSIS
Creates modified row with change notation (old=>new).
#>
function New-ModifiedRow {
    param(
        [PSObject]$Row1,
        [PSObject]$Row2,
        [string[]]$AllHeaders,
        [string[]]$KeyHeaders
    )
    
    $modifiedRow = $Row1 | Select-Object *
    
    $allHeaders | Where-Object { $_ -notin $KeyHeaders } | ForEach-Object {
        if (-not (Compare-RowValues $Row1.$_ $Row2.$_)) {
            $modifiedRow.$_ = "$($Row1.$_)=>$($Row2.$_)"
        }
    }
    
    return $modifiedRow
}

<#
.SYNOPSIS
Determines column order: key headers, then compare headers, then remaining.
#>
function Get-OrderedColumns {
    param(
        [string[]]$KeyHeaders,
        [string[]]$CompareHeaders,
        [string[]]$AllHeaders
    )
    
    $columns = [System.Collections.Generic.List[string]]::new()
    
    # Add key headers first
    $columns.AddRange($KeyHeaders)
    
    # Add compare headers
    $columns.AddRange($CompareHeaders)
    
    # Add remaining headers
    $AllHeaders | Where-Object { $_ -notin $columns } | ForEach-Object {
        $columns.Add($_)
    }
    
    return $columns
}

<#
.SYNOPSIS
Categorizes records into unchanged, modified, new, and removed.
#>
function Categorize-Records {
    param(
        [PSObject[]]$Csv1,
        [PSObject[]]$Csv2,
        [string[]]$KeyHeaders,
        [string[]]$CompareHeaders,
        [string[]]$AllHeaders
    )
    
    $lookup2 = @{}
    $csv2 | ForEach-Object {
        $key = Get-CompositeKey $_ $KeyHeaders
        if ($key -and $key -notmatch '^\|+$') {
            $lookup2[$key] = $_
        }
    }
    
    $noChanges = [System.Collections.ArrayList]::new()
    $modified = [System.Collections.ArrayList]::new()
    $removed = [System.Collections.ArrayList]::new()
    
    $csv1 | ForEach-Object {
        $row1 = $_
        $key = Get-CompositeKey $row1 $KeyHeaders
        
        if ($lookup2.ContainsKey($key)) {
            $row2 = $lookup2[$key]
            
            if (Test-RowModified $row1 $row2 $CompareHeaders) {
                [void]$modified.Add((New-ModifiedRow $row1 $row2 $AllHeaders $KeyHeaders))
            } else {
                [void]$noChanges.Add($row1)
            }
            
            [void]$lookup2.Remove($key)
        } else {
            [void]$removed.Add($row1)
        }
    }
    
    # Remaining records in lookup2 are new
    $new = [System.Collections.ArrayList]::new()
    $lookup2.Values | ForEach-Object {
        [void]$new.Add($_)
    }
    
    return @{
        NoChanges  = $noChanges
        Modified   = $modified
        New        = $new
        Removed    = $removed
    }
}

<#
.SYNOPSIS
Generates Markdown formatted report.
#>
function Get-MarkdownReport {
    param(
        [hashtable]$CategorizedRecords,
        [string[]]$Columns,
        [string[]]$CompareHeaders,
        [string]$KeyHeadersText,
        [string]$CompareHeadersText,
        [string]$File1,
        [string]$File2
    )
    
    $output = "# CSV Comparison Report`n`n"
    $output += "## Comparison Details`n`n"
    $output += "- **Key Headers:** $KeyHeadersText`n"
    $output += "- **Compared Headers:** $CompareHeadersText`n"
    $output += "- **File1:** $File1`n"
    $output += "- **File2:** $File2`n`n"
    
    foreach ($category in @("NoChanges", "New", "Removed", "Modified")) {
        $records = $CategorizedRecords[$category]
        if ($records.Count -eq 0) { continue }
        
        $title = @{
            "NoChanges" = "No Changes"
            "New"       = "New Records"
            "Removed"   = "Removed Records"
            "Modified"  = "Modified Records"
        }[$category]
        
        $output += "## $title`n`n"
        
        $headerLine = ($Columns | ForEach-Object {
            if ($_ -in $CompareHeaders) { "``$_``" } else { $_ }
        }) -join " | "
        
        $output += "| $headerLine |`n"
        $output += "| $(($Columns | ForEach-Object { "---" }) -join " | ") |`n"
        
        $records | ForEach-Object {
            $rec = $_
            $values = @($Columns | ForEach-Object { $rec.$_ })
            $output += "| $($values -join " | ") |`n"
        }
        
        $output += "`n"
    }
    
    return $output
}

<#
.SYNOPSIS
Generates console-formatted report with plain text tables.
#>
function Get-ConsoleReport {
    param(
        [hashtable]$CategorizedRecords,
        [string[]]$Columns
    )
    
    $output = ""
    
    if ($CategorizedRecords["NoChanges"].Count -gt 0) {
        $output += "No Changes:`n"
        $output += ($CategorizedRecords["NoChanges"] | Format-Table | Out-String) + "`n"
    }
    
    if ($CategorizedRecords["New"].Count -gt 0) {
        $output += "New Records:`n"
        $output += ($CategorizedRecords["New"] | Format-Table | Out-String) + "`n"
    }
    
    if ($CategorizedRecords["Removed"].Count -gt 0) {
        $output += "Removed Records:`n"
        $output += ($CategorizedRecords["Removed"] | Format-Table | Out-String) + "`n"
    }
    
    if ($CategorizedRecords["Modified"].Count -gt 0) {
        $output += "Modified Records:`n"
        $output += Get-ConsoleTable $CategorizedRecords["Modified"] $Columns
    }
    
    return $output
}

<#
.SYNOPSIS
Formats records as fixed-width console table.
#>
function Get-ConsoleTable {
    param(
        [System.Collections.ArrayList]$Records,
        [string[]]$Columns
    )
    
    # Calculate column widths
    $maxLens = @{}
    $Columns | ForEach-Object {
        $maxLens[$_] = $_.Length
    }
    
    $Records | ForEach-Object {
        $record = $_
        $Columns | ForEach-Object {
            $val = $record.$_
            if ($val -and $val.Length -gt $maxLens[$_]) {
                $maxLens[$_] = $val.Length
            }
        }
    }
    
    # Build table
    $tableOutput = ""
    
    # Headers
    $Columns | ForEach-Object {
        $tableOutput += [string]::Format("{0,-$($maxLens[$_])}`t", $_)
    }
    $tableOutput += "`n"
    
    # Rows
    $Records | ForEach-Object {
        $record = $_
        $Columns | ForEach-Object {
            $tableOutput += [string]::Format("{0,-$($maxLens[$_])}`t", $record.$_)
        }
        $tableOutput += "`n"
    }
    
    return $tableOutput
}

# ============================================================================
# Main Script
# ============================================================================

# Validate files exist
if (-not (Test-Path $File1)) {
    throw "File not found: $File1"
}
if (-not (Test-Path $File2)) {
    throw "File not found: $File2"
}

# Read CSV files
$csv1 = Import-Csv -Path $File1
$csv2 = Import-Csv -Path $File2

if (-not $csv1 -or -not $csv2) {
    throw "One or both CSV files are empty"
}

# Get all headers
$allHeaders = $csv1[0] | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name

# Parse key and compare headers
$keyHeaderList = Parse-Headers $KeyHeaders $allHeaders
$compareHeaderList = if ($CompareHeaders) { 
    Parse-Headers $CompareHeaders $allHeaders 
} else { 
    $allHeaders | Where-Object { $_ -notin $keyHeaderList } 
}

# Order columns
$columns = Get-OrderedColumns $keyHeaderList $compareHeaderList $allHeaders

# Categorize records
$categorizedRecords = Categorize-Records $csv1 $csv2 $keyHeaderList $compareHeaderList $allHeaders

# Generate report
$backtickedHeaders = ($compareHeaderList | ForEach-Object { "``$_``" }) -join ", "
$keyHeadersText = $keyHeaderList -join ", "

if ($Markdown) {
    $report = Get-MarkdownReport $categorizedRecords $columns $compareHeaderList $keyHeadersText $backtickedHeaders $File1 $File2
    
    if ($OutputFile) {
        $report | Out-File $OutputFile -Force
    } else {
        Write-Host $report
    }
} else {
    $report = Get-ConsoleReport $categorizedRecords $columns
    Write-Output $report
}
