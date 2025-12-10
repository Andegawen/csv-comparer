# Compare-CSV.Tests.ps1

Describe "Compare-CSV.ps1 Tests" {

    BeforeEach {
        # Create temp files for testing
        $tempFile1 = [System.IO.Path]::GetTempFileName()
        $tempFile2 = [System.IO.Path]::GetTempFileName()
        $outputFile = [System.IO.Path]::GetTempFileName()

        # Sample data
        @"
ID,Name,Age,LastLogin
1,Alice,25,2023-01-01
2,Bob,30,2023-01-02
"@ | Out-File $tempFile1 -Encoding UTF8

        @"
ID,Name,Age,LastLogin
1,Alice,25,2023-01-01
2,Bob,31,2023-01-02
3,Charlie,35,2023-01-03
"@ | Out-File $tempFile2 -Encoding UTF8
    }

    AfterEach {
        Remove-Item $tempFile1 -ErrorAction SilentlyContinue
        Remove-Item $tempFile2 -ErrorAction SilentlyContinue
        Remove-Item $outputFile -ErrorAction SilentlyContinue
    }

    It "Should identify no changes when all records match" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,Alice
"@ | Out-File $file1
        @"
ID,Name
1,Alice
"@ | Out-File $file2

        # Act (capture console output)
        $output = & ./Compare-CSV.ps1 -File1 $file1 -File2 $file2 -KeyHeaders "ID" -CompareHeaders "Name"

        # Assert
        ($output -join "`n") | Should BeLike "*No Changes:*"
        ($output -join "`n") | Should BeLike "*Alice*"

        Remove-Item $file1, $file2
    }

    It "Should identify new and removed records" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,Alice
"@ | Out-File $file1
        @"
ID,Name
2,Bob
"@ | Out-File $file2

        # Act
        $output = & ./Compare-CSV.ps1 -File1 $file1 -File2 $file2 -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*New Records:*"
        ($output -join "`n") | Should BeLike "*Bob*"
        ($output -join "`n") | Should BeLike "*Removed Records:*"
        ($output -join "`n") | Should BeLike "*Alice*"

        Remove-Item $file1, $file2
    }

    It "Should show modified records with changes" {
        # Act
        $output = & ./Compare-CSV.ps1 -File1 $tempFile1 -File2 $tempFile2 -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*Modified Records:*"
        ($output -join "`n") | Should BeLike "*30=>31*"
    }

    It "Should handle specific compare headers" {
        # Act
        $output = & ./Compare-CSV.ps1 -File1 $tempFile1 -File2 $tempFile2 -KeyHeaders "ID" -CompareHeaders "Age"

        # Assert
        ($output -join "`n") | Should BeLike "*Modified Records:*"
        # Since only Age differs and is compared, should detect modification
        # Also, should show all differences even if not compared
        ($output -join "`n") | Should BeLike "*30=>31*"
    }

    It "Should output in Markdown format" {
        # Arrange
        $mdFile = [System.IO.Path]::GetTempFileName()

        # Act
        $output = & ./Compare-CSV.ps1 -File1 $tempFile1 -File2 $tempFile2 -KeyHeaders "ID" -Markdown -OutputFile $mdFile 2>&1

        # Assert
        $content = Get-Content $mdFile -Raw
        $content | Should BeLike "*# CSV Comparison Report*"
        $content | Should BeLike "*## Modified Records*"
        $content | Should BeLike "*| ID |*"

        Remove-Item $mdFile
    }

    It "Should handle case-insensitive comparisons" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,alice
"@ | Out-File $file1
        @"
ID,Name
1,Alice
"@ | Out-File $file2

        # Act
        $output = & ./Compare-CSV.ps1 -File1 $file1 -File2 $file2 -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*No Changes:*"
        # Since case insensitive, should be no changes

        Remove-Item $file1, $file2
    }

    # Note: Parameter validation tests removed as they may cause interactive prompts in some environments
}
