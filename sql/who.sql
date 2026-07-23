-- exatb-name: who
-- exatb-description: Show the current database, instance, container, and client session identity.
-- exatb-license: Pack-free

column db_unique_name format a20
column database_role  format a18
column open_mode      format a12
column instance_name  format a16
column host_name      format a32
column con_name       format a30
column session_user   format a20
column service_name   format a30
column module         format a35

select d.db_unique_name,
       d.database_role,
       d.open_mode,
       i.instance_name,
       i.host_name,
       i.thread#,
       i.status instance_status,
       i.database_status,
       sys_context('USERENV', 'CON_ID') con_id,
       sys_context('USERENV', 'CON_NAME') con_name,
       sys_context('USERENV', 'SESSION_USER') session_user,
       sys_context('USERENV', 'SID') sid,
       sys_context('USERENV', 'SERVICE_NAME') service_name,
       s.serial#,
       s.module,
       s.action
from v$database d
cross join v$instance i
left join v$session s
  on s.sid = to_number(sys_context('USERENV', 'SID'));

column db_unique_name clear
column database_role clear
column open_mode clear
column instance_name clear
column host_name clear
column con_name clear
column session_user clear
column service_name clear
column module clear
