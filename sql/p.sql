-- exatb-name: p
-- exatb-description: List usable containers and switch to a selected CON_ID (0 cancels).
-- exatb-license: Pack-free
--
-- Oracle 19c/23ai, SQL*Plus and SQLcl. Run as a user allowed to query the
-- dynamic performance views and ALTER SESSION SET CONTAINER (normally SYSDBA).

set verify off

column exatb_p_original_con_id new_value exatb_p_original_con_id noprint
column exatb_p_original_ident  new_value exatb_p_original_ident  noprint
column exatb_p_preflight       new_value exatb_p_preflight       noprint

select to_number(sys_context('USERENV', 'CON_ID')) exatb_p_original_con_id,
       case when d.cdb = 'YES' then
         /* Pre-quoting preserves case; ENQUOTE_NAME validates the DB-derived identifier. */
         dbms_assert.enquote_name(
           '"' || replace(sys_context('USERENV', 'CON_NAME'), '"', '""') || '"'
         )
       else '"NONCDB"'
       end exatb_p_original_ident,
       case
         when d.cdb <> 'YES' then '_exatb_p_abort_noncdb.sql'
         when exists (
                select 1
                from v$transaction t
                join v$session s on s.saddr = t.ses_addr
                where s.sid = to_number(sys_context('USERENV', 'SID'))
              ) then '_exatb_p_abort_transaction.sql'
         else '_exatb_p_select.sql'
       end exatb_p_preflight
from v$database d;

@@&exatb_p_preflight

show con_name

column exatb_p_original_con_id clear
column exatb_p_original_ident clear
column exatb_p_preflight clear
column exatb_p_action clear
column exatb_p_target_ident clear
undefine exatb_p_original_con_id
undefine exatb_p_original_ident
undefine exatb_p_preflight
undefine exatb_p_target_con_id
undefine exatb_p_action
undefine exatb_p_target_ident
set verify on
