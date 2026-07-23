-- exatb-name: dg
-- exatb-description: Show Data Guard role, transport destinations, apply state, and lag metrics.
-- exatb-license: Pack-free

column db_unique_name format a22
column database_role  format a18
column open_mode      format a12
column protection_mode format a22
column switchover_status format a24
column destination    format a32
column recovery_mode  format a24
column error           format a55
column name            format a24
column value           format a24
column unit            format a28
column time_computed   format a20
column datum_time      format a20

select db_unique_name,
       database_role,
       open_mode,
       protection_mode,
       protection_level,
       switchover_status,
       force_logging
from v$database;

select dest_id,
       status,
       type,
       db_unique_name,
       database_mode,
       recovery_mode,
       destination,
       archived_seq#,
       applied_seq#,
       error
from v$archive_dest_status
where status <> 'INACTIVE'
order by dest_id;

select name,
       value,
       unit,
       time_computed,
       datum_time
from v$dataguard_stats
order by name;

prompt
prompt === NOT EXECUTED: broker investigation commands ===
prompt dgmgrl / "show configuration verbose"
prompt dgmgrl / "show configuration lag"

column db_unique_name clear
column database_role clear
column open_mode clear
column protection_mode clear
column switchover_status clear
column destination clear
column recovery_mode clear
column error clear
column name clear
column value clear
column unit clear
column time_computed clear
column datum_time clear
