# CSV Comparer

A PowerShell utility that compares two CSV files and generates a detailed difference report. This tool identifies records that have been added, removed, modified, or remained unchanged between two CSV versions.

## Project Purpose

The Compare-CSV tool helps users understand what has changed between two versions of a CSV file. It's useful for:
- Data auditing and compliance verification
- Tracking changes in datasets between versions
- Identifying data migrations or updates
- Generating change reports in Markdown format

## Features

- **Key-based Comparison**: Uses a specified column as the unique identifier to match records between files
- **Selective Column Comparison**: Compare all columns or specific ones you care about
- **Change Detection**: Categorizes records as:
  - **No Changes**: Records identical in both files
  - **Modified Records**: Records where specified columns differ (shows old=>new values)
  - **New Records**: Records present in File2 but not in File1
  - **Removed Records**: Records present in File1 but not in File2
- **Markdown Output**: Generates formatted Markdown reports with tables
- **Flexible Output**: Display to console or save to file

## Usage

### Basic Command

```pwsh
.\Compare-CSV.ps1 -File1 .\test1.csv -File2 .\test2.csv -KeyHeader ID -CompareHeaders "Name,Age" -Markdown -OutputFile "result.md"
```

### Parameters

- **PreviousSnapshot** (required): Path to the previous CSV snapshot file
- **NewSnapshot** (required): Path to the new CSV snapshot file  
- **KeyHeaders** (required): Column name(s) to use as the unique identifier for matching records. Use comma-separated values for compound keys (e.g., "ID,Category" to use both ID and Category columns together as the composite key)
- **CompareHeaders** (optional): Comma-separated list of column names to compare. If omitted, all columns except KeyHeaders are compared
- **Markdown** (optional): Output in Markdown table format
- **OutputFile** (optional): File path to save the output. If omitted, output goes to console

### Example

```pwsh
# Single key header
.\Compare-CSV.ps1 -PreviousSnapshot .\test1.csv -NewSnapshot .\test2.csv -KeyHeaders ID -CompareHeaders "Name,Age" -Markdown -OutputFile "result.md"
```

This command compares test1.csv and test2.csv, using ID as the key, comparing only the Name and Age columns, and outputs the results as a Markdown file called result.md.

### Example with Compound Key

```pwsh
# Compound key (multiple columns)
.\Compare-CSV.ps1 -PreviousSnapshot .\test1.csv -NewSnapshot .\test2.csv -KeyHeaders "Category,ID" -CompareHeaders "Name,Price" -Markdown -OutputFile "result.md"
```

This command uses both Category and ID columns together as the composite key, treating only records that match on both columns as the same record.

## Testing

Run the included Pester tests to validate functionality:

```pwsh
cd tests/
Invoke-Pester .\Compare-CSV.Tests.ps1
```

The test suite verifies:
- Correct identification of unchanged records
- Proper detection of modified records
- Accurate identification of new and removed records
- Markdown output formatting
- Error handling for missing files and invalid headers
- Column structure mismatch detection
- Summary statistics accuracy
