# Automated Data Reconciliation and Batch Validation System (IBM Mainframe)

COBOL dual-engine matching system (Sequential PS + VSAM KSDS) orchestrated by JCL batch jobs (`DFSORT`, `IDCAMS`, `IEBGENER`) with an interactive REXX/ISPF 3270 front-end. Compares two fixed-length datasets whose primary keys sit at different column offsets (`1-6` vs `11-16`), supports both default sample data and interactive user-entered records, and writes `MATCHED`, `UNMATCH`, and `ERRORS` outputs.
