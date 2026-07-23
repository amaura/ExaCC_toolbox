-- exatb-name: fra
-- exatb-description: Show Fast Recovery Area capacity and usage by file type.
-- exatb-license: Pack-free

column name            format a48 heading FRA_DESTINATION
column limit_gb        format 9999990.00
column used_gb         format 9999990.00
column reclaimable_gb  format 9999990.00
column used_pct        format 990.00
column file_type       format a24
column pct_used        format 990.00
column pct_reclaimable format 990.00

select name,
       round(space_limit / power(1024, 3), 2) limit_gb,
       round(space_used / power(1024, 3), 2) used_gb,
       round(space_reclaimable / power(1024, 3), 2) reclaimable_gb,
       round(100 * space_used / nullif(space_limit, 0), 2) used_pct,
       number_of_files
from v$recovery_file_dest;

select file_type,
       round(percent_space_used, 2) pct_used,
       round(percent_space_reclaimable, 2) pct_reclaimable,
       number_of_files
from v$flash_recovery_area_usage
order by percent_space_used desc;

prompt
prompt === NOT EXECUTED: investigation commands ===
prompt RMAN> SHOW ALL;
prompt RMAN> REPORT OBSOLETE;
prompt RMAN> LIST ARCHIVELOG ALL;

column name clear
column limit_gb clear
column used_gb clear
column reclaimable_gb clear
column used_pct clear
column file_type clear
column pct_used clear
column pct_reclaimable clear
