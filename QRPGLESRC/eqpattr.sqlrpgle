**free
// ----------------------------------------------------------------
// EQPATTR - Equipment attach-rate analysis
// Finds non-equipment items sold on the same order as equipment
// items more than N times, per customer, and writes the results
// to EQPATTACH.
//
//   1 Customer number   char(10)  blank, 0 or *ALL = all customers
//   2 From invoice date YYYYMMDD
//   3 To invoice date   YYYYMMDD
//   4 Minimum together  optional, default 10 (keeps > N)
// ----------------------------------------------------------------
ctl-opt dftactgrp(*no) actgrp(*new)
        option(*srcstmt : *nodebugio) datfmt(*iso);

dcl-pi EQPATTR;
  pCust    char(10) const;
  pFrom    char(8)  const;
  pTo      char(8)  const;
  pMinCnt  char(5)  const options(*nopass);
end-pi;

dcl-s custLo    packed(9:0);
dcl-s custHi    packed(9:0);
dcl-s allCust   ind;
dcl-s custName  varchar(40);
dcl-s fromDate  date;
dcl-s toDate    date;
dcl-s fromNum   packed(8:0);
dcl-s toNum     packed(8:0);
dcl-s minTimes  int(10) inz(10);
dcl-s rowCnt    int(10);
dcl-s custCnt   int(10);
dcl-s msgText   varchar(256);

exec sql set option commit = *none,
                    datfmt = *iso,
                    closqlcsr = *endmod;

// ---- Validate parameters ---------------------------------------
monitor;
  if %trim(pCust) = '' or %trim(pCust) = '0'
     or %upper(%trim(pCust)) = '*ALL';
    allCust = *on;
    custLo  = 0;
    custHi  = 999999999;
  else;
    custLo  = %dec(%trim(pCust) : 9 : 0);
    custHi  = custLo;
  endif;

  fromDate = %date(pFrom : *iso0);
  toDate   = %date(pTo   : *iso0);
  fromNum  = %dec(pFrom : 8 : 0);
  toNum    = %dec(pTo   : 8 : 0);

  if %parms() >= 4 and %trim(pMinCnt) <> '';
    minTimes = %int(%trim(pMinCnt));
  endif;
on-error;
  dsply 'EQPATTR: invalid parameter(s)';
  *inlr = *on;
  return;
endmon;

if fromDate > toDate;
  dsply 'EQPATTR: from date is after to date';
  *inlr = *on;
  return;
endif;

// ---- Single customer: confirm it exists -------------------------
if not allCust;
  exec sql
    select trim(arnm01) into :custName
      from ARPMCUS
     where arno01 = :custLo
     fetch first 1 row only;

  if sqlcode = 100;
    dsply ('EQPATTR: customer ' + %char(custLo) + ' not found');
    *inlr = *on;
    return;
  elseif sqlcode < 0;
    exsr sqlError;
  endif;
endif;

// ---- Clear prior results for this customer(s) / range -----------
exec sql
  delete from EQPATTACH
   where CUSTNO between :custLo and :custHi
     and FROMDATE = :fromDate
     and TODATE   = :toDate;

if sqlcode < 0;
  exsr sqlError;
endif;

// ---- Build and insert ------------------------------------------
exec sql
  insert into EQPATTACH
        (CUSTNO, CUSTNAME, FROMDATE, TODATE,
         EQPPROD, EQPITEM, EQPDESC, EQPORDERS, EQPAVGORD, EQPAVGSHP,
         ASCPROD, ASCITEM, ASCDESC,
         TIMESTOG, PCTORDERS, AVGQTYORD, AVGQTYSHP)
  with
  -- 1. Order lines in range, flagged as equipment or not
  lines as (
    select a.arno01  as custno,
           a.oeno04  as ordno,
           b.ivno04  as prod,
           b.ivno07  as item,
           c.ivdn01  as descr,
           b.oeqy01  as qty_ord,
           b.oeqy03  as qty_shp,
           case
             when c.ivcd18 in ('EQP','DPG','MDS','OEC')
              and 'SUP' not in (c.ivcd14, c.ivcd15, c.ivcd16)
             then 'Y' else 'N'
           end       as equipment
      from oeptohy a
      join oeptoly b on a.oeno01 = b.oeno01
      join ivpmstr c on b.ivno07 = c.ivno07
     where a.arno01 between :custLo and :custHi
       and a.oecd08 = 'O'
       and b.ivno04 <> ' '
       and a.oecc02 * 1000000 + a.oeyr02 * 10000
         + a.oemo02 * 100     + a.oedy02
           between :fromNum and :toNum
  ),
  -- 2. One row per customer + order + product
  order_item as (
    select custno, ordno, prod, equipment,
           sum(qty_ord) as qty_ord,
           sum(qty_shp) as qty_shp
      from lines
     group by custno, ordno, prod, equipment
  ),
  -- 3. Item number / description per product
  prodinfo as (
    select prod, max(item) as item, max(descr) as descr
      from lines
     group by prod
  ),
  -- 4. One name per customer (guards against duplicate ARPMCUS rows)
  cust as (
    select arno01, max(trim(arnm01)) as custname
      from ARPMCUS
     where arno01 between :custLo and :custHi
     group by arno01
  ),
  -- 5. Equipment order counts per customer
  eqp as (
    select custno, prod,
           count(*)                              as orders,
           cast(avg(qty_ord * 1.0) as dec(11,4)) as avg_ord,
           cast(avg(qty_shp * 1.0) as dec(11,4)) as avg_shp
      from order_item
     where equipment = 'Y'
     group by custno, prod
  ),
  -- 6. Equipment / non-equipment pairs on the same order
  pairs as (
    select e.custno,
           e.prod                                  as eprod,
           n.prod                                  as nprod,
           count(*)                                as times,
           cast(avg(n.qty_ord * 1.0) as dec(11,4)) as avg_ord,
           cast(avg(n.qty_shp * 1.0) as dec(11,4)) as avg_shp
      from order_item e
      join order_item n
        on n.custno = e.custno
       and n.ordno  = e.ordno
       and n.equipment = 'N'
     where e.equipment = 'Y'
     group by e.custno, e.prod, n.prod
    having count(*) > :minTimes
  )
  select p.custno, coalesce(cu.custname, ' '), :fromDate, :toDate,
         p.eprod, pe.item, pe.descr, q.orders, q.avg_ord, q.avg_shp,
         p.nprod, pn.item, pn.descr,
         p.times,
         cast(p.times * 1.0 / q.orders as dec(7,4)),
         p.avg_ord, p.avg_shp
    from pairs p
    join eqp      q  on q.custno = p.custno and q.prod = p.eprod
    join prodinfo pe on pe.prod  = p.eprod
    join prodinfo pn on pn.prod  = p.nprod
    left join cust cu on cu.arno01 = p.custno;

if sqlcode < 0;
  exsr sqlError;
endif;

exec sql get diagnostics :rowCnt = ROW_COUNT;

exec sql
  select count(distinct CUSTNO) into :custCnt
    from EQPATTACH
   where CUSTNO between :custLo and :custHi
     and FROMDATE = :fromDate and TODATE = :toDate;

dsply ('EQPATTR: ' + %char(rowCnt) + ' pairs, '
                   + %char(custCnt) + ' customer(s)');

*inlr = *on;
return;

// ---- SQL error handler -----------------------------------------
begsr sqlError;
  exec sql get diagnostics condition 1 :msgText = MESSAGE_TEXT;
  dsply %subst('SQL ' + %char(sqlcode) + ' ' + msgText : 1 : 52);
  *inlr = *on;
  return;
endsr;
