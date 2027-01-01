-- Keep student-portal class positions consistent with the Admin Results page.
-- Position is based on the sum of all recorded subject scores, not the average.
create or replace function public.get_my_class_position(
  p_academic_year text,
  p_term text
)
returns table (class_position bigint, class_total numeric)
language sql
stable
security definer
set search_path = ''
as $function$
  with current_student as (
    select s.id as student_id, s.class_id
    from public.profiles p
    join public.students s on s.id = p.student_record_id
    where p.id = (select auth.uid())
      and p.role = 'student'
      and s.class_id is not null
      and s.status = 'active'
  ),
  student_totals as (
    select s.id as student_id,
           sum(coalesce(r.ca_score, 0) + coalesce(r.exam_score, 0))::numeric as total_score
    from current_student cs
    join public.students s on s.class_id = cs.class_id and s.status = 'active'
    join public.results r on r.student_id = s.id
    where r.academic_year = p_academic_year and r.term = p_term
    group by s.id
  ),
  ranked_students as (
    select student_id, total_score,
           rank() over (order by total_score desc) as position
    from student_totals
  )
  select rs.position, round(rs.total_score, 1)
  from ranked_students rs
  join current_student cs on cs.student_id = rs.student_id;
$function$;

revoke all on function public.get_my_class_position(text, text) from public;
revoke all on function public.get_my_class_position(text, text) from anon;
grant execute on function public.get_my_class_position(text, text) to authenticated;

comment on function public.get_my_class_position(text, text) is
  'Returns only the signed-in student’s class position and total for the requested session and term; position is ranked by the sum of all subject scores.';
