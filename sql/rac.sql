-- exatb-name: rac
-- exatb-description: Show RAC instance membership, status, threads, hosts, and startup times.
-- exatb-license: Pack-free

column current_instance format a7 heading CURRENT
column instance_name    format a16
column host_name        format a32
column status           format a10
column database_status  format a18
column startup_time     format a19
column version          format a18

select case when inst_id = to_number(sys_context('USERENV', 'INSTANCE'))
            then '*' end current_instance,
       inst_id,
       instance_number,
       instance_name,
       host_name,
       thread#,
       status,
       database_status,
       parallel,
       to_char(startup_time, 'YYYY-MM-DD HH24:MI:SS') startup_time,
       version
from gv$instance
order by inst_id;

column current_instance clear
column instance_name clear
column host_name clear
column status clear
column database_status clear
column startup_time clear
column version clear
