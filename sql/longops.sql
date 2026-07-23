-- exatb-name: longops
-- exatb-description: Show in-progress long operations across RAC instances with progress and ETA.
-- exatb-license: Pack-free

column username       format a16
column opname         format a34
column target         format a30
column units          format a12
column sql_id         format a13
column started        format a19
column pct_complete   format 990.00
column elapsed_min    format 999990.0
column remaining_min  format 999990.0

select inst_id,
       con_id,
       sid,
       serial#,
       username,
       sql_id,
       opname,
       target,
       round(100 * sofar / nullif(totalwork, 0), 2) pct_complete,
       units,
       round(elapsed_seconds / 60, 1) elapsed_min,
       round(time_remaining / 60, 1) remaining_min,
       to_char(start_time, 'YYYY-MM-DD HH24:MI:SS') started
from gv$session_longops
where totalwork > 0
  and sofar < totalwork
order by time_remaining desc nulls last;

column username clear
column opname clear
column target clear
column units clear
column sql_id clear
column started clear
column pct_complete clear
column elapsed_min clear
column remaining_min clear
