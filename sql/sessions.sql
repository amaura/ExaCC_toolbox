-- exatb-name: sessions
-- exatb-description: List foreground database sessions across RAC instances, active sessions first.
-- exatb-license: Pack-free

column username        format a18
column status          format a8
column machine         format a28
column module          format a32
column event           format a38
column wait_class      format a15
column sql_id          format a13
column logon_time      format a19

select inst_id,
       con_id,
       sid,
       serial#,
       username,
       status,
       sql_id,
       sql_child_number child#,
       event,
       wait_class,
       seconds_in_wait,
       machine,
       module,
       to_char(logon_time, 'YYYY-MM-DD HH24:MI:SS') logon_time
from gv$session
where type = 'USER'
  and username is not null
order by case status when 'ACTIVE' then 0 else 1 end,
         last_call_et desc,
         inst_id,
         sid;

column username clear
column status clear
column machine clear
column module clear
column event clear
column wait_class clear
column sql_id clear
column logon_time clear
