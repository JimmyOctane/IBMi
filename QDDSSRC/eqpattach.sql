CREATE TABLE JAMIEDEV/EQPATTACH (
  CUSTNO     DEC(9,0)      NOT NULL,          -- customer (ARNO01)
  CUSTNAME   CHAR(40)      NOT NULL,          -- ARNM01
  FROMDATE   DATE          NOT NULL,          -- invoice date range used
  TODATE     DATE          NOT NULL,
  EQPPROD    CHAR(15)      NOT NULL,          -- equipment product (IVNO04)
  EQPITEM    DEC(9,0)      NOT NULL,          -- equipment item (IVNO07)
  EQPDESC    CHAR(50)      NOT NULL,
  EQPORDERS  INTEGER       NOT NULL,          -- orders containing the equipment
  EQPAVGORD  DEC(11,4)     NOT NULL,          -- avg qty ordered of equipment
  EQPAVGSHP  DEC(11,4)     NOT NULL,          -- avg qty shipped of equipment
  ASCPROD    CHAR(15)      NOT NULL,          -- associated (non-equipment) product
  ASCITEM    DEC(9,0)      NOT NULL,
  ASCDESC    CHAR(50)      NOT NULL,
  TIMESTOG   INTEGER       NOT NULL,          -- orders with both items
  PCTORDERS  DEC(7,4)      NOT NULL,          -- TIMESTOG / EQPORDERS
  AVGQTYORD  DEC(11,4)     NOT NULL,          -- avg qty ordered of associated item
  AVGQTYSHP  DEC(11,4)     NOT NULL,          -- avg qty shipped of associated item
  RUNTS      TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT EQPATTACH_PK
    PRIMARY KEY (CUSTNO, FROMDATE, TODATE, EQPPROD, ASCPROD)
);
