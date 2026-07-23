-- exatb-name: locks
-- exatb-description: Show blocked sessions, their final blockers, and review-only kill commands.
-- exatb-license: Pack-free

column waiting_user  format a16
column waiting_event format a35
column waiting_sql   format a13
column blocker_user  format a16
column blocker_sql   format a13

select w.inst_id waiting_inst,
       w.sid waiting_sid,
       w.serial# waiting_serial,
       w.username waiting_user,
       w.sql_id waiting_sql,
       w.event waiting_event,
       w.seconds_in_wait,
       w.final_blocking_instance blocker_inst,
       w.final_blocking_session blocker_sid,
       b.serial# blocker_serial,
       b.username blocker_user,
       b.sql_id blocker_sql
from gv$session w
left join gv$session b
  on b.inst_id = w.final_blocking_instance
 and b.sid = w.final_blocking_session
where w.final_blocking_session is not null
order by w.seconds_in_wait desc;

prompt
prompt === NOT EXECUTED: exact blocker-session kill commands (review before use) ===
column exatb_lock_command format a100 heading COMMAND

select distinct
       'ALTER SYSTEM KILL SESSION ''' || b.sid || ',' || b.serial# ||
       ',@' || b.inst_id || ''' IMMEDIATE;' exatb_lock_command
from gv$session w
join gv$session b
  on b.inst_id = w.final_blocking_instance
 and b.sid = w.final_blocking_session
where w.final_blocking_session is not null
order by exatb_lock_command;

column waiting_user clear
column waiting_event clear
column waiting_sql clear
column blocker_user clear
column blocker_sql clear
column exatb_lock_command clear
