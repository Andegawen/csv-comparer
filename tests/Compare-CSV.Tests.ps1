# Compare-CSV.Tests.ps1

Describe "Compare-CSV.ps1 Tests" {

    BeforeEach {
        # Create temp files for testing
        $previousFile = [System.IO.Path]::GetTempFileName()
        $newFile = [System.IO.Path]::GetTempFileName()
        $outputFile = [System.IO.Path]::GetTempFileName()

        # Sample data
        @"
ID,Name,Age,LastLogin
1,Alice,25,2023-01-01
2,Bob,30,2023-01-02
"@ | Out-File $previousFile -Encoding UTF8

        @"
ID,Name,Age,LastLogin
1,Alice,25,2023-01-01
2,Bob,31,2023-01-02
3,Charlie,35,2023-01-03
"@ | Out-File $newFile -Encoding UTF8
    }

    AfterEach {
        Remove-Item $previousFile -ErrorAction SilentlyContinue
        Remove-Item $newFile -ErrorAction SilentlyContinue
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
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" -CompareHeaders "Name"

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
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*New Records:*"
        ($output -join "`n") | Should BeLike "*Bob*"
        ($output -join "`n") | Should BeLike "*Removed Records:*"
        ($output -join "`n") | Should BeLike "*Alice*"

        Remove-Item $file1, $file2
    }

    It "Should show modified records with changes" {
        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot $newFile -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*Modified Records:*"
        ($output -join "`n") | Should BeLike "*30=>31*"
    }

    It "Should handle specific compare headers" {
        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot $newFile -KeyHeaders "ID" -CompareHeaders "Age"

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
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot $newFile -KeyHeaders "ID" -Markdown -OutputFile $mdFile 2>&1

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
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*No Changes:*"
        # Since case insensitive, should be no changes

        Remove-Item $file1, $file2
    }

    # Note: Parameter validation tests removed as they may cause interactive prompts in some environments

    # ========== Error Handling Tests ==========

    It "Should fail when PreviousSnapshot does not exist" {
        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot "nonexistent1.csv" -NewSnapshot $newFile -KeyHeaders "ID" -ErrorAction SilentlyContinue 2>$null
        
        # Assert
        $LASTEXITCODE | Should Be 1
    }

    It "Should fail when NewSnapshot does not exist" {
        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot "nonexistent2.csv" -KeyHeaders "ID" -ErrorAction SilentlyContinue 2>$null
        
        # Assert
        $LASTEXITCODE | Should Be 1
    }

    It "Should fail with invalid key header" {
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

        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "InvalidHeader" -ErrorAction SilentlyContinue 2>$null

        # Assert
        $LASTEXITCODE | Should Be 1

        Remove-Item $file1, $file2
    }

    It "Should fail with invalid compare header" {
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

        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" -CompareHeaders "InvalidHeader" -ErrorAction SilentlyContinue 2>$null

        # Assert
        $LASTEXITCODE | Should Be 1

        Remove-Item $file1, $file2
    }

    It "Should fail when CSV file is empty" {
        # Arrange
        $emptyFile = [System.IO.Path]::GetTempFileName()
        "" | Out-File $emptyFile -Force

        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $emptyFile -NewSnapshot $newFile -KeyHeaders "ID" -ErrorAction SilentlyContinue 2>$null

        # Assert
        $LASTEXITCODE | Should Be 1

        Remove-Item $emptyFile
    }

    # ========== Summary Statistics Tests ==========

    It "Should display summary statistics in console output" {
        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot $newFile -KeyHeaders "ID"

        # Assert
        ($output -join "`n") | Should BeLike "*SUMMARY STATISTICS*"
        ($output -join "`n") | Should BeLike "*Total Records (PreviousSnapshot):*"
        ($output -join "`n") | Should BeLike "*Total Records (NewSnapshot):*"
        ($output -join "`n") | Should BeLike "*Change Percentage:*"
    }

    It "Should display summary statistics in Markdown output" {
        # Arrange
        $mdFile = [System.IO.Path]::GetTempFileName()

        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $previousFile -NewSnapshot $newFile -KeyHeaders "ID" -Markdown -OutputFile $mdFile | Out-Null

        # Assert
        $content = Get-Content $mdFile -Raw
        $content | Should BeLike "*## Statistics*"
        $content | Should BeLike "*Total Records*"
        $content | Should BeLike "*Change %*"

        Remove-Item $mdFile
    }

    It "Should calculate correct statistics" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,Alice
2,Bob
3,Charlie
"@ | Out-File $file1
        @"
ID,Name
1,Alice
2,Bob2
4,David
"@ | Out-File $file2

        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID"

        # Assert
        # Expected: 1 unchanged, 1 modified, 1 removed, 1 new = 3 total in file1, 3 total in file2
        ($output -join "`n") | Should BeLike "*Total Records (PreviousSnapshot):*3*"
        ($output -join "`n") | Should BeLike "*Total Records (NewSnapshot):*3*"
        ($output -join "`n") | Should BeLike "*Unchanged:*1*"
        ($output -join "`n") | Should BeLike "*Modified:*1*"
        ($output -join "`n") | Should BeLike "*Removed:*1*"
        ($output -join "`n") | Should BeLike "*New:*1*"

        Remove-Item $file1, $file2
    }

    # ========== Column Mismatch Detection Tests ==========

    It "Should detect extra columns in File2" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,Alice
"@ | Out-File $file1
        @"
ID,Name,ExtraColumn
1,Alice,Extra
"@ | Out-File $file2

        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" 2>&1

        # Assert
        ($output -join "`n") | Should BeLike "*Column*mismatch*"
        ($output -join "`n") | Should BeLike "*ExtraColumn*"

        Remove-Item $file1, $file2
    }

    It "Should detect missing columns in File2" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name,Age
1,Alice,25
"@ | Out-File $file1
        @"
ID,Name
1,Alice
"@ | Out-File $file2

        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" 2>&1

        # Assert
        ($output -join "`n") | Should BeLike "*Column*mismatch*"
        ($output -join "`n") | Should BeLike "*Age*"

        Remove-Item $file1, $file2
    }

    It "Should not show mismatch warning when columns match" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
ID,Name,Age
1,Alice,25
"@ | Out-File $file1
        @"
ID,Name,Age
1,Alice,25
"@ | Out-File $file2

        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" 2>&1

        # Assert - should not contain column mismatch warning
        $outputStr = $output -join "`n"
        $outputStr | Should Not BeLike "*Column*mismatch*"

        Remove-Item $file1, $file2
    }

    It "Should display column mismatch in Markdown output" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        $mdFile = [System.IO.Path]::GetTempFileName()
        @"
ID,Name
1,Alice
"@ | Out-File $file1
        @"
ID,Name,Extra
1,Alice,X
"@ | Out-File $file2

        # Act
        & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "ID" -Markdown -OutputFile $mdFile | Out-Null

        # Assert
        $content = Get-Content $mdFile -Raw
        $content | Should BeLike "*Column Structure Mismatch*"
        $content | Should BeLike "*Extra*"

        Remove-Item $file1, $file2, $mdFile
    }

    # ========== Compound Key Tests ==========

    It "Should handle compound keys correctly" {
        # Arrange
        $file1 = [System.IO.Path]::GetTempFileName()
        $file2 = [System.IO.Path]::GetTempFileName()
        @"
Category,ProductID,Name
Electronics,1,Laptop
Electronics,2,Mouse
"@ | Out-File $file1
        @"
Category,ProductID,Name
Electronics,1,Laptop
Electronics,2,Mouse2
"@ | Out-File $file2

        # Act
        $output = & ../Compare-CSV.ps1 -PreviousSnapshot $file1 -NewSnapshot $file2 -KeyHeaders "Category,ProductID"

        # Assert
        ($output -join "`n") | Should BeLike "*Modified Records*"
        ($output -join "`n") | Should BeLike "*Mouse=>Mouse2*"

        Remove-Item $file1, $file2
    }
}
