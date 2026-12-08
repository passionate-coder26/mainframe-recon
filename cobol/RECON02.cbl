       IDENTIFICATION DIVISION.
       PROGRAM-ID. RECON02.
      *-----------------------------------------------------------*
      *  RECON02 - VSAM KSDS VERSION OF THE RECONCILIATION        *
      *  1. READS TWO VSAM KSDS CLUSTERS (KEYS AT OFFSETS 0 & 10) *
      *  2. PASS 1: READ KSDS1 SEQ & RANDOM KEY LOOKUP IN KSDS2   *
      *  3. PASS 2: READ KSDS2 SEQ & RANDOM KEY LOOKUP IN KSDS1   *
      *  4. WRITES MATCHED / UNMATCH / ERRORS FILES               *
      *-----------------------------------------------------------*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT KSDS1 ASSIGN TO KSDS1
              ORGANIZATION IS INDEXED
              ACCESS MODE IS DYNAMIC
              RECORD KEY IS K1-ID
              FILE STATUS IS WS-FS1.
           SELECT KSDS2 ASSIGN TO KSDS2
              ORGANIZATION IS INDEXED
              ACCESS MODE IS DYNAMIC
              RECORD KEY IS K2-ID
              FILE STATUS IS WS-FS2.
           SELECT MATCHED ASSIGN TO MATCHED.
           SELECT UNMATCH ASSIGN TO UNMATCH.
           SELECT ERRFILE ASSIGN TO ERRFILE.
       DATA DIVISION.
       FILE SECTION.
       FD  KSDS1
           RECORD CONTAINS 80 CHARACTERS.
       01  KSDS1-REC.
           05 K1-ID        PIC X(6).
           05 K1-NAME      PIC X(20).
           05 K1-AMT       PIC X(9).
           05 FILLER       PIC X(45).
       FD  KSDS2
           RECORD CONTAINS 80 CHARACTERS.
       01  KSDS2-REC.
           05 K2-REF       PIC X(10).
           05 K2-ID        PIC X(6).
           05 K2-NAME      PIC X(20).
           05 K2-AMT       PIC X(9).
           05 FILLER       PIC X(35).
       FD  MATCHED RECORDING MODE F BLOCK CONTAINS 0 RECORDS.
       01  MATCHED-REC     PIC X(80).
       FD  UNMATCH RECORDING MODE F BLOCK CONTAINS 0 RECORDS.
       01  UNMATCH-REC     PIC X(80).
       FD  ERRFILE RECORDING MODE F BLOCK CONTAINS 0 RECORDS.
       01  ERR-REC         PIC X(80).
       WORKING-STORAGE SECTION.
       01  WS-FS1          PIC X(2) VALUE SPACES.
       01  WS-FS2          PIC X(2) VALUE SPACES.
       01  OUT-LINE        PIC X(80).
       01  EOF-K1          PIC X VALUE 'N'.
       01  EOF-K2          PIC X VALUE 'N'.
       01  CNT-IN1         PIC 9(6) VALUE 0.
       01  CNT-IN2         PIC 9(6) VALUE 0.
       01  CNT-MATCH       PIC 9(6) VALUE 0.
       01  CNT-UNM         PIC 9(6) VALUE 0.
       01  CNT-ERR         PIC 9(6) VALUE 0.
       PROCEDURE DIVISION.
       MAIN-PARA.
           OPEN INPUT KSDS1 KSDS2
           IF WS-FS1 NOT = '00' OR WS-FS2 NOT = '00'
              DISPLAY 'VSAM OPEN ERROR - FS1: ' WS-FS1
                      ' FS2: ' WS-FS2
              MOVE 12 TO RETURN-CODE
              STOP RUN
           END-IF
           OPEN OUTPUT MATCHED UNMATCH ERRFILE
           PERFORM PASS1-KSDS1
           PERFORM PASS2-KSDS2
           CLOSE KSDS1 KSDS2 MATCHED UNMATCH ERRFILE
           DISPLAY 'RECON02 (VSAM KSDS VERSION)'
           DISPLAY 'FILE1 RECORDS : ' CNT-IN1
           DISPLAY 'FILE2 RECORDS : ' CNT-IN2
           DISPLAY 'MATCHED       : ' CNT-MATCH
           DISPLAY 'UNMATCHED     : ' CNT-UNM
           DISPLAY 'ERRORS        : ' CNT-ERR
           STOP RUN.
       PASS1-KSDS1.
           MOVE LOW-VALUES TO K1-ID
           START KSDS1 KEY IS NOT LESS THAN K1-ID
              INVALID KEY MOVE 'Y' TO EOF-K1
           END-START
           IF EOF-K1 = 'N'
              PERFORM READ-KSDS1-NEXT
           END-IF
           PERFORM UNTIL EOF-K1 = 'Y'
              MOVE K1-ID TO K2-ID
              READ KSDS2
                 INVALID KEY
                    MOVE SPACES TO OUT-LINE
                    STRING 'ONLY IN FILE1: ' K1-ID ' ' K1-NAME
                       DELIMITED BY SIZE INTO OUT-LINE
                    WRITE UNMATCH-REC FROM OUT-LINE
                    ADD 1 TO CNT-UNM
                 NOT INVALID KEY
                    PERFORM CHECK-MATCH
              END-READ
              PERFORM READ-KSDS1-NEXT
           END-PERFORM.
       READ-KSDS1-NEXT.
           READ KSDS1 NEXT RECORD
              AT END MOVE 'Y' TO EOF-K1
              NOT AT END ADD 1 TO CNT-IN1
           END-READ.
       PASS2-KSDS2.
           MOVE LOW-VALUES TO K2-ID
           START KSDS2 KEY IS NOT LESS THAN K2-ID
              INVALID KEY MOVE 'Y' TO EOF-K2
           END-START
           IF EOF-K2 = 'N'
              PERFORM READ-KSDS2-NEXT
           END-IF
           PERFORM UNTIL EOF-K2 = 'Y'
              MOVE K2-ID TO K1-ID
              READ KSDS1
                 INVALID KEY
                    MOVE SPACES TO OUT-LINE
                    STRING 'ONLY IN FILE2: ' K2-ID ' ' K2-NAME
                       DELIMITED BY SIZE INTO OUT-LINE
                    WRITE UNMATCH-REC FROM OUT-LINE
                    ADD 1 TO CNT-UNM
              END-READ
              PERFORM READ-KSDS2-NEXT
           END-PERFORM.
       READ-KSDS2-NEXT.
           READ KSDS2 NEXT RECORD
              AT END MOVE 'Y' TO EOF-K2
              NOT AT END ADD 1 TO CNT-IN2
           END-READ.
       CHECK-MATCH.
           IF K1-AMT IS NOT NUMERIC OR K2-AMT IS NOT NUMERIC
              MOVE SPACES TO OUT-LINE
              STRING 'BAD AMOUNT   : ' K1-ID ' ' K1-AMT ' '
                 K2-AMT DELIMITED BY SIZE INTO OUT-LINE
              WRITE ERR-REC FROM OUT-LINE
              ADD 1 TO CNT-ERR
           ELSE
              IF K1-AMT NOT = K2-AMT
                 MOVE SPACES TO OUT-LINE
                 STRING 'AMT MISMATCH : ' K1-ID ' ' K1-AMT ' '
                    K2-AMT DELIMITED BY SIZE INTO OUT-LINE
                 WRITE ERR-REC FROM OUT-LINE
                 ADD 1 TO CNT-ERR
              ELSE
                 MOVE SPACES TO OUT-LINE
                 STRING K1-ID ' ' K1-NAME ' ' K1-AMT
                    DELIMITED BY SIZE INTO OUT-LINE
                 WRITE MATCHED-REC FROM OUT-LINE
                 ADD 1 TO CNT-MATCH
              END-IF
           END-IF.
