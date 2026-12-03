**FREE
//==============================================================================
// Program: PGPLOGIN
// Purpose: Validate and claim a production sign-on token.
//
// If an unused PGPPROD record exists and is less than three hours old, it is
// claimed for the current user. Expired records are marked used, a message is
// displayed, and the pass-through session is ended.
//==============================================================================

Ctl-Opt DftActGrp(*No) ActGrp(*New) Option(*SrcStmt:*NoDebugIO);

Dcl-F PGPLOGIND WorkStn UsrOpn;

// Program status data structure supplies the current IBM i user profile.
Dcl-Ds PSDS Psds Qualified;
  ProgramName Char(10) Pos(1);
  JobName     Char(10) Pos(244);
  UserId      Char(10) Pos(254);
End-Ds;

// QCMDEXC is used to sign off when no token exists.
Dcl-PR QCMDEXC ExtPgm('QCMDEXC');
  Command Char(3000) Options(*VarSize);
  CommandLength Packed(15:5);
End-PR;

Dcl-S command Char(3000);
Dcl-S commandLength Packed(15:5);
Dcl-S lowUsedTimestamp Timestamp Inz(*LOVAL);
Dcl-S currentUser Char(10);
Dcl-S currentDevice Char(10);
Dcl-S tokenId Char(26);
Dcl-S tokenEntered Timestamp;
Dcl-S claimedRows Int(10);

Open PGPLOGIND;
currentUser = PSDS.UserId;
// For an interactive IBM i job, the PSDS job name is the workstation/device ID.
currentDevice = PSDS.JobName;

// Retire unused tokens that have been waiting for more than six hours.
Exec SQL
  UPDATE PGPPROD
     SET TOKENUSED = 'D',
         PRODMESS = 'Token expired without use.'
   WHERE TOKENUSED = 'N'
     AND ENTERTS < CURRENT_TIMESTAMP - 6 HOURS;

// Select one currently unused token and its creation timestamp. The subsequent
// update repeats the unused-token predicate to make the claim safe when
// multiple users sign on.
Exec SQL
  SELECT UNIQUEID, ENTERTS
    INTO :tokenId, :tokenEntered
    FROM PGPPROD
   WHERE TOKENUSED = 'N'
     AND USEDTS = :lowUsedTimestamp
   ORDER BY ENTERTS
   FETCH FIRST 1 ROW ONLY;

If SQLCOD = 0;
  If tokenEntered < %Timestamp() - %Hours(3);
    // Expire the token so it cannot be claimed by another sign-on.
    Exec SQL
      UPDATE PGPPROD
         SET USERID = :currentUser,
             TOKENUSED = 'Y',
             DEVICEID = :currentDevice,
             USEDTS = CURRENT_TIMESTAMP
       WHERE UNIQUEID = :tokenId
         AND TOKENUSED = 'N'
         AND USEDTS = :lowUsedTimestamp;

    Exec SQL
      GET DIAGNOSTICS :claimedRows = ROW_COUNT;

    If SQLCOD = 0 And claimedRows = 1;
      MESSAGE1 = 'Current session ID has expired.';
      Write WINDOWFMT1;
      Exfmt NOTOKENFMT;
      command = 'SIGNOFF';
      commandLength = %Len(%TrimR(command));
      QCMDEXC(command : commandLength);
      Close PGPLOGIND;
      *InLR = *On;
      Return;
    EndIf;
  Else;
    Exec SQL
      UPDATE PGPPROD
         SET USERID = :currentUser,
             TOKENUSED = 'Y',
             DEVICEID = :currentDevice,
             USEDTS = CURRENT_TIMESTAMP
       WHERE UNIQUEID = :tokenId
         AND TOKENUSED = 'N'
         AND USEDTS = :lowUsedTimestamp;

    Exec SQL
      GET DIAGNOSTICS :claimedRows = ROW_COUNT;

    If SQLCOD = 0 And claimedRows = 1;
      // The token was claimed successfully; allow the caller to continue.
      Close PGPLOGIND;
      *InLR = *On;
      Return;
    EndIf;
  EndIf;
EndIf;

// No token was available, or another sign-on claimed it first.
MESSAGE1 = 'No production tokens found.';
Write WINDOWFMT1;
Exfmt NOTOKENFMT;

command = 'SIGNOFF';
commandLength = %Len(%TrimR(command));
QCMDEXC(command : commandLength);

Close PGPLOGIND;
*InLR = *On;
Return;

