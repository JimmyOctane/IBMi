**FREE
//==============================================================================
// Program: PGPLOGIN
// Purpose: Validate and claim a production sign-on token.
//
// If an unused PGPPROD record exists, it is claimed for the current user and
// control returns to the caller.  If no token is available, a message is
// displayed and the pass-through session is ended.
//==============================================================================

Ctl-Opt DftActGrp(*No) ActGrp(*New) Option(*SrcStmt:*NoDebugIO);

Dcl-F PGPLOGIND WorkStn UsrOpn;

// Program status data structure supplies the current IBM i user profile.
Dcl-Ds PSDS Psds Qualified;
  ProgramName Char(10) Pos(1);
  UserId      Char(10) Pos(254);
End-Ds;

// QCMDEXC is used to terminate the pass-through session when no token exists.
Dcl-PR QCMDEXC ExtPgm('QCMDEXC');
  Command Char(3000) Options(*VarSize);
  CommandLength Packed(15:5);
End-PR;

Dcl-S command Char(3000);
Dcl-S commandLength Packed(15:5);
Dcl-S lowUsedTimestamp Timestamp Inz(*LOVAL);
Dcl-S currentUser Char(10);
Dcl-S tokenId Char(26);
Dcl-S claimedRows Int(10);

currentUser = PSDS.UserId;

// Select one currently unused token.  The subsequent update repeats the
// low-value predicate to make the claim safe when multiple users sign on.
Exec SQL
  SELECT UNIQUEID
    INTO :tokenId
    FROM PGPPROD
   WHERE USEDTS = :lowUsedTimestamp
   FETCH FIRST 1 ROW ONLY;

If SQLCOD = 0;
  Exec SQL
    UPDATE PGPPROD
       SET USERID = :currentUser,
           USEDTS = CURRENT_TIMESTAMP
     WHERE UNIQUEID = :tokenId
       AND USEDTS = :lowUsedTimestamp;

  Exec SQL
    GET DIAGNOSTICS :claimedRows = ROW_COUNT;

  If SQLCOD = 0 And claimedRows = 1;
    // The token was claimed successfully; allow the caller to continue.
    *InLR = *On;
    Return;
  EndIf;
EndIf;

// No token was available, or another sign-on claimed it first.
Open PGPLOGIND;
Write WINDOWFMT1;
Exfmt NOTOKENFMT;

command = 'ENDPASTHR';
commandLength = %Len(%TrimR(command));
QCMDEXC(command : commandLength);

Close PGPLOGIND;
*InLR = *On;
Return;

