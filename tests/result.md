# CSV Comparison Report

## Comparison Details

- **Key Headers:** ID
- **Compared Headers:** `Age`, `LastLogin`, `Name`
- **Previous Snapshot:** test1.csv
- **New Snapshot:** test2.csv

## Statistics

| Metric | Count |
|--------|-------|
| Total Records (PreviousSnapshot) | 4 |
| Total Records (NewSnapshot) | 4 |
| Unchanged | 0 |
| Modified | 3 |
| New | 1 |
| Removed | 1 |
| **Change %** | **75%** |

## ⚠️ Column Structure Mismatch

**Extra in File2:** Tag

## New Records

| ID | `Age` | `LastLogin` | `Name` |
| --- | --- | --- | --- |
| 4 | 40 | 2023-01-04 | David |

## Removed Records

| ID | `Age` | `LastLogin` | `Name` |
| --- | --- | --- | --- |
| 3 | 35 | 2023-01-03 | Charlie |

## Modified Records

| ID | `Age` | `LastLogin` | `Name` |
| --- | --- | --- | --- |
| 1 | 25 | 2023-01-01=>2023-01-02 | Alice |
| 2 | 30=>31 | 2023-01-02=>2023-01-03 | Bob |
| 15 | 25=>26 | 2025-01-01 | Jeremy=>Beremy |


