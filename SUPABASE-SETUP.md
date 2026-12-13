# GSS Kugiji — Secure database setup

This folder contains the first database schema for the GSS Kugiji school website.

## What this creates
- Staff/student profile roles
- Class and arm records
- Student biodata and admission numbers
- Daily attendance
- Examination results (CA out of 40 and examination out of 60)
- School announcements
- Row Level Security (RLS) policies

**Important:** This SQL creates the database structure and access rules. It does not make the website live or create an administrator account by itself.

## Setup steps
1. Create a Supabase account at https://supabase.com/ and create a new project.
2. Choose a strong, unique database password and keep it private.
3. In the project, open **SQL Editor**.
4. Open `schema.sql` from this repository, copy all its contents, paste them into SQL Editor, and run it.
5. In **Authentication → Users**, create the first administrator using an email address you control.
6. In SQL Editor, run the final administrator-profile statement at the bottom of `schema.sql`, replacing the example email with that exact email and choosing the administrator's display name.
7. In **Project Settings → API** (or **Data API / API Keys**, depending on the dashboard version), copy the Project URL and the publishable/anon key only.

## Keep these private
- Never send or publish your database password.
- Never put the `service_role` or secret key in website HTML or JavaScript.
- Do not add real student data until the login, role checks and database connection have been tested.

## Next connection step
Once the project is created, provide the **Project URL** and the **publishable/anon key** here. These are intended for browser-side use with Row Level Security enabled. Do not provide passwords, private keys, or service-role keys.
