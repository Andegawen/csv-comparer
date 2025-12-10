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

# Read the CSV files
$csv1 = Import-Csv -Path $File1
$csv2 = Import-Csv -Path $File2

# Parse compound key headers
$keyHeaderList = $KeyHeaders -split ',' | ForEach-Object { $_.Trim() }

# Get all headers from csv1, assuming csv2 has same structure
$allHeaders = $csv1[0] | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name

$headers = if ($CompareHeaders) { $CompareHeaders -split ',' | ForEach-Object { $_.Trim() } } else { $allHeaders | Where-Object { $_ -notin $keyHeaderList } }

# Function to build composite key from row and key headers
function Get-CompositeKey {
    param($row, $keyHeaders)
    return ($keyHeaders | ForEach-Object { $row.$_ }) -join "|"
}

# Create a lookup for csv2 based on compound key headers
$lookup2 = @{}
foreach ($row in $csv2) {
    $key = Get-CompositeKey $row $keyHeaderList
    if ($key -and $key -notmatch '^\|+$') { $lookup2[$key] = $row }
}

$noChanges = @()
$newRecords = @()
$removedRecords = @()
$modifiedRecords = @()

# Process csv1
foreach ($row in $csv1) {
    $key = Get-CompositeKey $row $keyHeaderList
    if ($lookup2.Contains($key)) {
        $row2 = $lookup2[$key]
        $modified = $false
        foreach ($hdr in $headers) {
            if ([string]::Compare($row.$hdr, $row2.$hdr, [System.StringComparison]::OrdinalIgnoreCase) -ne 0) {
                $modified = $true
                break
            }
        }
        if ($modified) {
            $modRow = $row | Select-Object *
            foreach ($hdr in ($allHeaders | Where-Object { $_ -notin $keyHeaderList })) {
                if ([string]::Compare($row.$hdr, $row2.$hdr, [System.StringComparison]::OrdinalIgnoreCase) -ne 0) {
                    $modRow.$hdr = "$($row.$hdr)=>$($row2.$hdr)"
                }
            }
            $modifiedRecords += $modRow
        } else {
            $noChanges += $row
        }
        # Mark as processed
        $lookup2.Remove($key)
    } else {
        $removedRecords += $row
    }
}

# Remaining in lookup2 are new records
foreach ($key in $lookup2.Keys) {
    $newRecords += $lookup2[$key]
}

$columns = @() + $keyHeaderList
$columns += $headers
$columns += $allHeaders | Where-Object { $_ -notin $keyHeaderList -and $_ -notin $headers }
$columns = $columns | Select-Object -Unique

$markdownOutput = "# CSV Comparison Report`n`n"

$markdownOutput += "## Comparison Details`n`n"

$markdownOutput += "- **Key Headers:** $($keyHeaderList -join ', ')`n"

$backtickedHeaders = ($headers | ForEach-Object { "``$_``" }) -join ", "
$markdownOutput += "- **Compared Headers:** $backtickedHeaders`n"

$markdownOutput += "- **File1:** $File1`n"

$markdownOutput += "- **File2:** $File2`n"

$markdownOutput += "`n"

# Output results
if ($Markdown) {
    function Write-MarkdownTable($title, $records, [ref]$output) {
        if (-not $records) { return }
        $output.Value += "## $title`n`n"
        $headerLine = ($columns | ForEach-Object {
            $hdrval = "$_"
            if ($_ -in $headers) { "``$hdrval``" } else { $hdrval }
        }) -join " | "
        $output.Value += "| $headerLine |`n"
        $sep = ($columns | ForEach-Object { "---" }) -join " | "
        $output.Value += "| $sep |`n"
        foreach ($rec in $records) {
            $vals = $columns | ForEach-Object { $rec.$_ }
            $valsLine = $vals -join " | "
            $output.Value += "| $valsLine |`n"
        }
        $output.Value += "`n"
    }

    Write-MarkdownTable "No Changes" $noChanges ([ref]$markdownOutput)
    Write-MarkdownTable "New Records" $newRecords ([ref]$markdownOutput)
    Write-MarkdownTable "Removed Records" $removedRecords ([ref]$markdownOutput)
    Write-MarkdownTable "Modified Records" $modifiedRecords ([ref]$markdownOutput)

    if ($OutputFile) {
        $markdownOutput | Out-File $OutputFile -Force
    } else {
        Write-Host $markdownOutput
    }
} else {
    if ($noChanges) {
        Write-Output "No Changes:"
        Write-Output ($noChanges | Format-Table | Out-String)
    }

    if ($newRecords) {
        Write-Output "New Records:"
        Write-Output ($newRecords | Format-Table | Out-String)
    }

    if ($removedRecords) {
        Write-Output "Removed Records:"
        Write-Output ($removedRecords | Format-Table | Out-String)
    }

    if ($modifiedRecords) {
        Write-Output "Modified Records:"
        $maxLens = @{}
        foreach ($col in $columns) {
            $maxLens[$col] = $col.Length
            foreach ($rec in $modifiedRecords) {
                $val = $rec.$col
                if ($val.Length -gt $maxLens[$col]) { $maxLens[$col] = $val.Length }
            }
        }
        $tableOutput = ""
        # Headers
        foreach ($col in $columns) {
            $tableOutput += [string]::Format("{0,-$($maxLens[$col])}`t", $col)
        }
        $tableOutput += "`n"
        # Rows
        foreach ($rec in $modifiedRecords) {
            foreach ($col in $columns) {
                $tableOutput += [string]::Format("{0,-$($maxLens[$col])}`t", $rec.$col)
            }
            $tableOutput += "`n"
        }
        Write-Output $tableOutput
    }
}
