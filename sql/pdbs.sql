-- exatb-name: pdbs
-- exatb-description: List visible containers by instance with open state and size.
-- exatb-license: Pack-free

column current_container format a7 heading CURRENT
column name              format a30 heading CONTAINER_NAME
column open_mode         format a10
column restricted        format a10
column open_time         format a19
column total_gb          format 9999990.00

select case when con_id = to_number(sys_context('USERENV', 'CON_ID'))
             and inst_id = to_number(sys_context('USERENV', 'INSTANCE'))
            then '*' end current_container,
       con_id,
       name,
       inst_id,
       open_mode,
       restricted,
       to_char(open_time, 'YYYY-MM-DD HH24:MI:SS') open_time,
       round(total_size / power(1024, 3), 2) total_gb
from gv$containers
order by con_id, inst_id;

column current_container clear
column name clear
column open_mode clear
column restricted clear
column open_time clear
column total_gb clear
