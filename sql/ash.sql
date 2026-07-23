-- exatb-name: ash
-- exatb-description: Summarize the last 15 minutes of in-memory ASH by session, SQL, and wait.
-- exatb-license: Diagnostics Pack
-- One-second ASH sampling is assumed; SAMPLES is therefore approximately active seconds.

column username      format a16
column sql_id        format a13
column session_state format a10
column wait_class    format a15
column event         format a38
column module        format a30
column samples       format 9999990
column first_sample  format a19
column last_sample   format a19

select *
from (
  select a.inst_id,
         a.con_id,
         a.session_id sid,
         a.session_serial# serial#,
         max(u.username) username,
         a.sql_id,
         a.session_state,
         case when a.session_state = 'WAITING' then a.wait_class end wait_class,
         case when a.session_state = 'WAITING' then a.event end event,
         a.module,
         count(*) samples,
         to_char(min(a.sample_time), 'YYYY-MM-DD HH24:MI:SS') first_sample,
         to_char(max(a.sample_time), 'YYYY-MM-DD HH24:MI:SS') last_sample
  from gv$active_session_history a
  left join cdb_users u
    on u.con_id = a.con_id
   and u.user_id = a.user_id
  where a.sample_time >= systimestamp - interval '15' minute
  group by a.inst_id,
           a.con_id,
           a.session_id,
           a.session_serial#,
           a.sql_id,
           a.session_state,
           case when a.session_state = 'WAITING' then a.wait_class end,
           case when a.session_state = 'WAITING' then a.event end,
           a.module
  order by count(*) desc
)
where rownum <= 50;

column username clear
column sql_id clear
column session_state clear
column wait_class clear
column event clear
column module clear
column samples clear
column first_sample clear
column last_sample clear
