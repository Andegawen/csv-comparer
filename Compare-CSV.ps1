param (
    [Parameter(Mandatory = $true)]
    [string]$PreviousSnapshot,

    [Parameter(Mandatory = $true)]
    [string]$NewSnapshot,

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
Detects if File2 has different columns than File1.
#>
function Test-ColumnStructureMatch {
    param(
        [string[]]$Csv1Headers,
        [string[]]$Csv2Headers
    )
    
    $csv1HeaderSet = [System.Collections.Generic.HashSet[string]]::new($Csv1Headers)
    $csv2HeaderSet = [System.Collections.Generic.HashSet[string]]::new($Csv2Headers)
    
    $missingInCsv2 = [System.Linq.Enumerable]::Except($csv1HeaderSet, $csv2HeaderSet)
    $extraInCsv2 = [System.Linq.Enumerable]::Except($csv2HeaderSet, $csv1HeaderSet)
    
    return @{
        Match          = $csv1HeaderSet.SetEquals($csv2HeaderSet)
        MissingInCsv2  = @($missingInCsv2)
        ExtraInCsv2    = @($extraInCsv2)
    }
}

<#
.SYNOPSIS
Calculates summary statistics for categorized records.
#>
function Get-ComparisonStatistics {
    param(
        [hashtable]$CategorizedRecords
    )
    
    $noChangesCount = $CategorizedRecords["NoChanges"].Count
    $modifiedCount = $CategorizedRecords["Modified"].Count
    $newCount = $CategorizedRecords["New"].Count
    $removedCount = $CategorizedRecords["Removed"].Count
    $totalCsv1 = $noChangesCount + $modifiedCount + $removedCount
    $totalCsv2 = $noChangesCount + $modifiedCount + $newCount
    
    return @{
        NoChanges      = $noChangesCount
        Modified       = $modifiedCount
        New            = $newCount
        Removed        = $removedCount
        TotalFile1     = $totalCsv1
        TotalFile2     = $totalCsv2
        ChangePercent  = if ($totalCsv1 -gt 0) { [math]::Round(($modifiedCount / $totalCsv1 * 100), 2) } else { 0 }
    }
}

<#
.SYNOPSIS
Formats comparison statistics into Markdown.
#>
function Get-StatisticsMarkdown {
    param(
        [hashtable]$Statistics
    )
    
    $md = "## Statistics`n`n"
    $md += "| Metric | Count |`n"
    $md += "|--------|-------|`n"
    $md += "| Total Records (PreviousSnapshot) | $($Statistics['TotalFile1']) |`n"
    $md += "| Total Records (NewSnapshot) | $($Statistics['TotalFile2']) |`n"
    $md += "| Unchanged | $($Statistics['NoChanges']) |`n"
    $md += "| Modified | $($Statistics['Modified']) |`n"
    $md += "| New | $($Statistics['New']) |`n"
    $md += "| Removed | $($Statistics['Removed']) |`n"
    $md += "| **Change %** | **$($Statistics['ChangePercent'])%** |`n`n"
    
    return $md
}

<#
.SYNOPSIS
Formats comparison statistics for console output.
#>
function Get-StatisticsConsole {
    param(
        [hashtable]$Statistics
    )
    
    $output = "`n=== SUMMARY STATISTICS ===`n"
    $output += "Total Records (PreviousSnapshot):    $($Statistics['TotalFile1'])`n"
    $output += "Total Records (NewSnapshot):        $($Statistics['TotalFile2'])`n"
    $output += "Unchanged:                          $($Statistics['NoChanges'])`n"
    $output += "Modified:                           $($Statistics['Modified'])`n"
    $output += "New:                                $($Statistics['New'])`n"
    $output += "Removed:                            $($Statistics['Removed'])`n"
    $output += "Change Percentage:                  $($Statistics['ChangePercent'])%`n"
    $output += "========================`n`n"
    
    return $output
}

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
        [string]$PreviousSnapshot,
        [string]$NewSnapshot,
        [hashtable]$Statistics,
        [hashtable]$ColumnMismatch
    )
    
    $output = "# CSV Comparison Report`n`n"
    $output += "## Comparison Details`n`n"
    $output += "- **Key Headers:** $KeyHeadersText`n"
    $output += "- **Compared Headers:** $CompareHeadersText`n"
    $output += "- **Previous Snapshot:** $PreviousSnapshot`n"
    $output += "- **New Snapshot:** $NewSnapshot`n`n"
    
    # Add statistics
    $output += Get-StatisticsMarkdown $Statistics
    
    # Add column mismatch warning if applicable
    if (-not $ColumnMismatch["Match"]) {
        $output += "## ⚠️ Column Structure Mismatch`n`n"
        if ($ColumnMismatch["MissingInCsv2"].Count -gt 0) {
            $output += "**Missing in File2:** $($ColumnMismatch['MissingInCsv2'] -join ', ')`n`n"
        }
        if ($ColumnMismatch["ExtraInCsv2"].Count -gt 0) {
            $output += "**Extra in File2:** $($ColumnMismatch['ExtraInCsv2'] -join ', ')`n`n"
        }
    }
    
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
        [string[]]$Columns,
        [hashtable]$Statistics,
        [hashtable]$ColumnMismatch
    )
    
    $output = ""
    
    # Add statistics
    $output += Get-StatisticsConsole $Statistics
    
    # Add column mismatch warning if applicable
    if (-not $ColumnMismatch["Match"]) {
        $output += "⚠️  COLUMN STRUCTURE MISMATCH`n"
        if ($ColumnMismatch["MissingInCsv2"].Count -gt 0) {
            $output += "Missing in File2: $($ColumnMismatch['MissingInCsv2'] -join ', ')`n"
        }
        if ($ColumnMismatch["ExtraInCsv2"].Count -gt 0) {
            $output += "Extra in File2: $($ColumnMismatch['ExtraInCsv2'] -join ', ')`n"
        }
        $output += "`n"
    }
    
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

try {
    # Validate files exist
    if (-not (Test-Path $PreviousSnapshot)) {
        throw "File not found: $PreviousSnapshot"
    }
    if (-not (Test-Path $NewSnapshot)) {
        throw "File not found: $NewSnapshot"
    }

    # Read CSV files
    try {
        $csv1 = Import-Csv -Path $PreviousSnapshot -ErrorAction Stop
        $csv2 = Import-Csv -Path $NewSnapshot -ErrorAction Stop
    } catch {
        throw "Error reading CSV files: $($_.Exception.Message)"
    }

    if (-not $csv1 -or -not $csv2) {
        throw "One or both CSV files are empty"
    }

    # Get all headers
    try {
        $csv1Headers = $csv1[0] | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name
        $csv2Headers = $csv2[0] | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name
    } catch {
        throw "Error reading CSV headers: $($_.Exception.Message)"
    }

    # Check for column structure mismatch
    $columnMismatch = Test-ColumnStructureMatch $csv1Headers $csv2Headers
    if (-not $columnMismatch["Match"]) {
        Write-Warning @"
Column structure mismatch detected:
$(if ($columnMismatch["MissingInCsv2"].Count -gt 0) { "  Missing in File2: $($columnMismatch['MissingInCsv2'] -join ', ')" })
$(if ($columnMismatch["ExtraInCsv2"].Count -gt 0) { "  Extra in File2: $($columnMismatch['ExtraInCsv2'] -join ', ')" })
"@
    }

    # Parse key and compare headers
    try {
        $keyHeaderList = Parse-Headers $KeyHeaders $csv1Headers
        $compareHeaderList = if ($CompareHeaders) { 
            Parse-Headers $CompareHeaders $csv1Headers 
        } else { 
            $csv1Headers | Where-Object { $_ -notin $keyHeaderList } 
        }
    } catch {
        throw "Error parsing headers: $($_.Exception.Message)"
    }

    # Order columns
    $columns = Get-OrderedColumns $keyHeaderList $compareHeaderList $csv1Headers

    # Categorize records
    try {
        $categorizedRecords = Categorize-Records $csv1 $csv2 $keyHeaderList $compareHeaderList $csv1Headers
    } catch {
        throw "Error categorizing records: $($_.Exception.Message)"
    }

    # Calculate statistics
    $statistics = Get-ComparisonStatistics $categorizedRecords

    # Generate report
    $backtickedHeaders = ($compareHeaderList | ForEach-Object { "``$_``" }) -join ", "
    $keyHeadersText = $keyHeaderList -join ", "

    if ($Markdown) {
        try {
            $report = Get-MarkdownReport $categorizedRecords $columns $compareHeaderList $keyHeadersText $backtickedHeaders $PreviousSnapshot $NewSnapshot $statistics $columnMismatch
            
            if ($OutputFile) {
                $report | Out-File $OutputFile -Force -ErrorAction Stop
                Write-Host "Report saved to: $(Resolve-Path $OutputFile)"
            } else {
                Write-Host $report
            }
        } catch {
            throw "Error generating Markdown report: $($_.Exception.Message)"
        }
    } else {
        try {
            $report = Get-ConsoleReport $categorizedRecords $columns $statistics $columnMismatch
            Write-Output $report
        } catch {
            throw "Error generating console report: $($_.Exception.Message)"
        }
    }
} catch {
    Write-Error "Script execution failed: $($_.Exception.Message)" -ErrorAction Continue
    exit 1
}
