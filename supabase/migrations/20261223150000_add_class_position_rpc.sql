create or replace function public.get_my_class_position(
  p_academic_year text,
  p_term text
)
returns table (class_position bigint, class_average numeric)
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
  student_averages as (
    select s.id as student_id, avg(r.ca_score + r.exam_score)::numeric as average_score
    from current_student cs
    join public.students s on s.class_id = cs.class_id and s.status = 'active'
    join public.results r on r.student_id = s.id
    where r.academic_year = p_academic_year and r.term = p_term
    group by s.id
  ),
  ranked_students as (
    select student_id, average_score, rank() over (order by average_score desc) as position
    from student_averages
  )
  select rs.position, round(rs.average_score, 1)
  from ranked_students rs
  join current_student cs on cs.student_id = rs.student_id;
$function$;

revoke all on function public.get_my_class_position(text, text) from public;
revoke all on function public.get_my_class_position(text, text) from anon;
grant execute on function public.get_my_class_position(text, text) to authenticated;

comment on function public.get_my_class_position(text, text) is
  'Returns only the signed-in student’s class position and average for the requested session and term.';
