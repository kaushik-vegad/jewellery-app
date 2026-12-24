-- First add each person in Supabase: Authentication > Users > Add user,
-- with "Auto Confirm User" ticked. Then change the emails and names below,
-- paste this in SQL Editor and Run. Run it again to change a role.
insert into public.members (user_id, name, role)
select u.id, p.name, p.role
from (values
  ('wife@example.com', 'Owner 1', 'owner'),
  ('you@example.com', 'Owner 2', 'owner')
  -- add a comma above, then: ('helper@example.com', 'Helper', 'helper')
) as p (email, name, role)
join auth.users u on lower(u.email) = lower(p.email)
on conflict (user_id) do update set name = excluded.name, role = excluded.role;

-- Everyone who can open the shop. Check the list is right.
select m.name, m.role, u.email
from public.members m join auth.users u on u.id = m.user_id;
