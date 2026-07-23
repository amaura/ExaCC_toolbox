-- exatb-name: sqlmon
-- exatb-description: List recent Real-Time SQL Monitoring executions and exact report queries.
-- exatb-license: Tuning Pack

column username       format a16
column status         format a20
column sql_id         format a13
column sql_exec_start format a19
column elapsed_s      format 999999990.0
column cpu_s          format 999999990.0
column read_gb        format 9999990.00
column sql_text       format a70

select *
from (
  select m.inst_id,
         m.con_id,
         m.sid,
         m.session_serial# serial#,
         m.username,
         m.status,
         m.sql_id,
         m.sql_exec_id,
         to_char(m.sql_exec_start, 'YYYY-MM-DD HH24:MI:SS') sql_exec_start,
         round(m.elapsed_time / 1e6, 1) elapsed_s,
         round(m.cpu_time / 1e6, 1) cpu_s,
         m.buffer_gets,
         round(m.physical_read_bytes / power(1024, 3), 2) read_gb,
         substr(m.sql_text, 1, 70) sql_text
  from gv$sql_monitor m
  where m.sql_exec_start >= sysdate - 1/24
    and m.px_server# is null
  order by m.sql_exec_start desc
)
where rownum <= 50;

prompt
prompt === NOT EXECUTED: exact text-report queries for listed executions ===
column exatb_sqlmon_command format a240 heading COMMAND

select 'SELECT DBMS_SQLTUNE.REPORT_SQL_MONITOR(' ||
       'sql_id => ''' || sql_id || ''', ' ||
       'sql_exec_id => ' || sql_exec_id || ', ' ||
       'sql_exec_start => TO_DATE(''' ||
       to_char(sql_exec_start, 'YYYY-MM-DD HH24:MI:SS') ||
       ''',''YYYY-MM-DD HH24:MI:SS''), ' ||
       'inst_id => ' || inst_id || ', ' ||
       'type => ''TEXT'', report_level => ''ALL'') FROM dual;'
       exatb_sqlmon_command
from gv$sql_monitor
where sql_exec_start >= sysdate - 1/24
  and sql_id is not null
  and sql_exec_id is not null
  and px_server# is null
order by sql_exec_start desc;

column username clear
column status clear
column sql_id clear
column sql_exec_start clear
column elapsed_s clear
column cpu_s clear
column read_gb clear
column sql_text clear
column exatb_sqlmon_command clear
