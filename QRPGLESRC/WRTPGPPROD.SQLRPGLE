**FREE
//==============================================================================
// Program: WRTPGPPROD
// Purpose: Prompt for a five-line product message and write it to the PGPPROD DDM.
//==============================================================================

Ctl-Opt DftActGrp(*No) ActGrp(*New) Option(*SrcStmt:*NoDebugIO)
        BndDir('ECBIND');

// Workstation display used to enter the five 60-character message fields.
Dcl-F PGPPRODD WorkStn UsrOpn InfDs(displayInfo);


// Remote DDM file in HD1100PD.
Dcl-F DDMPGPPROD Usage(*Output)
      ExtDesc('HD1100PD/DDMPGPPROD')
      ExtFile('HD1100PD/DDMPGPPROD');

// GETGUID service-program procedure prototype.
/COPY qcpysrc,GETGUID_CP

// IBM i command wrapper used to start the pass-through session.
/COPY qcpysrc,RUNCMND_CP

// Program status data structure supplies the current user profile.
Dcl-Ds PSDS Psds Qualified;
  ProgramName Char(10) Pos(1);
  UserId      Char(10) Pos(254);
End-Ds;

// Display-file information data structure.
Dcl-Ds displayInfo Qualified;
  FunctionKey Char(1) Pos(369);
End-Ds;

Dcl-S uniqueId Char(36);
Dcl-S uniqueId26 Char(26);
Dcl-S productMessage Char(5000) Inz(*Blanks);

// Result data structure for the externally described DDM record format.
Dcl-Ds productRecord LikeRec(PGPPROD : *Output);

Open PGPPRODD;
write dummy;
Write WINDOWFMT1;

Dow *On;
  TITLE = 'Production Logon with reason';
  SCRDATE = %Char(%Date() : *ISO);
  SCRTIME = %Char(%Time() : *ISO);

  Exfmt REASONFMT;

  If displayInfo.FunctionKey = X'33'
     Or displayInfo.FunctionKey = X'3C';
    Leave;
  EndIf;

  // Only F5 submits the message.  Do not write a record for Enter or
  // another non-cancel key while redisplaying the prompt.
  If displayInfo.FunctionKey <> X'35';
    Iter;
  EndIf;

  // Require at least one note line before allowing F5 to submit.
  If %Trim(REASON1) = ''
     And %Trim(REASON2) = ''
     And %Trim(REASON3) = ''
     And %Trim(REASON4) = ''
     And %Trim(REASON5) = '';
    VALIDMSG = 'Enter a note before pressing F5.';
    Iter;
  EndIf;

  productMessage = REASON1 + REASON2 + REASON3 + REASON4 + REASON5;
  uniqueId = ReturnGUID();

  // PGPPROD.UNIQUEID is CHAR(26), while GETGUID returns CHAR(36).
  uniqueId26 = %Subst(uniqueId : 1 : %Size(uniqueId26));
  productRecord.USERID = PSDS.UserId;
  productRecord.TOKENUSED = 'N';
  productRecord.DEVICEID = *Blanks;
  productRecord.ENTERTS = %Timestamp();
  productRecord.USEDTS = *LOVAL;
  productRecord.UNIQUEID = uniqueId26;
  productRecord.PRODMESS = productMessage;

  Monitor;
    Write PGPPROD productRecord;
  On-Error;
    Dsply 'PGPPROD DDM write failed.';
    Leave;
  EndMon;

  commandString = 'STRPASTHR RMTLOCNAME(ECMPRDSK)';
  OutErrorDS = runIBMCommand(commandString);
  Leave;
EndDo;

Close PGPPRODD;
*InLR = *On;
Return;
Return;

