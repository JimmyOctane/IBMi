**free
ctl-opt dftactgrp(*no) actgrp(*caller) option(*srcstmt:*nodebugio);

// DDM file in HD1100PD
dcl-f DDMPGPPROD usage(*input)
      extdesc('HD1100PD/DDMPGPPROD')
      extfile('HD1100PD/DDMPGPPROD')
      infds(fileInfo);

dcl-ds fileInfo;
  fileStatus *status;
end-ds;

dcl-ds pgpProdDS likerec(PGPPROD : *input);

dcl-s count int(10) inz(0);

monitor;
  read DDMPGPPROD pgpProdDS;
  dow not %eof(DDMPGPPROD);
    count += 1;
    // Use fields here, e.g. dsply %char(FIELDNAME);
    read DDMPGPPROD pgpProdDS;
  enddo;
on-error;
  dsply ('Error reading DDM file, status ' + %char(fileStatus));
endmon;

dsply ('Records read: ' + %char(count));
*inlr = *on;
return;
