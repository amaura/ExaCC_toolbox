prompt
prompt EXATB: temporarily switching to CDB$ROOT to enumerate containers ...
alter session set container = CDB$ROOT;

column exatb_p_current    format a7  heading CURRENT
column exatb_p_original   format a8  heading ORIGINAL
column exatb_p_name       format a30 heading CONTAINER_NAME
column exatb_p_open_mode  format a10 heading OPEN_MODE
column exatb_p_restricted format a10 heading RESTRICTED

select case when con_id = to_number(sys_context('USERENV', 'CON_ID'))
            then '*' end exatb_p_current,
       case when con_id = &exatb_p_original_con_id then '*' end exatb_p_original,
       con_id,
       name exatb_p_name,
       open_mode exatb_p_open_mode,
       restricted exatb_p_restricted
from v$containers
where con_id = 1
   or (name <> 'PDB$SEED' and nvl(application_seed, 'NO') <> 'YES')
order by con_id;

prompt
accept exatb_p_target_con_id number default 0 -
  prompt 'Target CON_ID (0 or Enter cancels and restores the original container): '

define exatb_p_target_ident = "_EXATB_INVALID_"
column exatb_p_action       new_value exatb_p_action       noprint
column exatb_p_target_ident new_value exatb_p_target_ident noprint

select case
         when &exatb_p_target_con_id = 0 then '_exatb_p_restore_cancel.sql'
         when count(case
                      when con_id = &exatb_p_target_con_id
                       and (con_id = 1 or (name <> 'PDB$SEED' and nvl(application_seed, 'NO') <> 'YES'))
                       and (con_id = 1 or open_mode in ('READ WRITE', 'READ ONLY', 'MIGRATE'))
                      then 1
                    end) = 1 then '_exatb_p_switch.sql'
         else '_exatb_p_restore_invalid.sql'
       end exatb_p_action,
       max(case
             when con_id = &exatb_p_target_con_id
              and (con_id = 1 or (name <> 'PDB$SEED' and nvl(application_seed, 'NO') <> 'YES'))
              and (con_id = 1 or open_mode in ('READ WRITE', 'READ ONLY', 'MIGRATE'))
             /* Pre-quoting preserves case; ENQUOTE_NAME validates the DB value. */
             then dbms_assert.enquote_name(
                    '"' || replace(name, '"', '""') || '"'
                  )
           end) exatb_p_target_ident
from v$containers;

@@&exatb_p_action

column exatb_p_current clear
column exatb_p_original clear
column exatb_p_name clear
column exatb_p_open_mode clear
column exatb_p_restricted clear
