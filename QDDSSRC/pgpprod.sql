-- =====================================================================
-- Production Note Tracking Table
-- Stores who entered/used a production note, with a unique 26-character ID
-- =====================================================================

CREATE OR REPLACE TABLE PGPPROD (
    USERID        CHAR(10)     NOT NULL,
    TOKENUSED     CHAR(1),
    DEVICEID      CHAR(10),
    ENTERTS       TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    USEDTS        TIMESTAMP,
    UNIQUEID      CHAR(26)     NOT NULL,
    PRODMESS      CHAR(5000)
)
ON REPLACE PRESERVE ROWS;

-- Optional comments for readability in IBM i tooling
LABEL ON TABLE PGPPROD IS 'Production Note Tracking';

LABEL ON COLUMN PGPPROD (
    USERID       IS 'User ID',
    TOKENUSED    IS 'Token Used',
    DEVICEID     IS 'Production Device ID',
    ENTERTS      IS 'Entered Timestamp',
    USEDTS       IS 'Used Timestamp',
    UNIQUEID     IS 'Unique ID',
    PRODMESS     IS 'Production Message'
);
