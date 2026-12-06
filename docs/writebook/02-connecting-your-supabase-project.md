---
title: Connecting Your Supabase Project
---
# Connecting Your Supabase Project

## TL;DR

- Create a free project at supabase.com.
- Paste `supabase/setup.sql` into its **SQL Editor** and run it.
- Copy the **Project ID** and the **anon / public** key (never the
  `service_role` key).
- In Waypoint, paste both into **Connect your Supabase project**, then create
  your account.
- On every other device, connect the same project and log in with the same
  account.

Waypoint's login screen offers three ways in: try it as a guest with no setup (your
data stays only in that browser), sign in with Google (your data lives in a
Waypoint folder in your own Drive), or connect your own
[Supabase](https://supabase.com) project — a real Postgres database, under your
account, that only your Waypoint app talks to. Google and Supabase both follow you
across devices; guest mode doesn't.

This chapter covers that last option. It takes about five minutes, once. Already
using guest mode? Settings has a "Move to Supabase" button that walks you through
this same setup and then imports everything you've already added.

## 1. Create a Supabase project

1. Go to [supabase.com](https://supabase.com) and sign up (free, no card required
   for the free tier).
2. Click **New project**.
3. Give it a name (e.g. "waypoint-tracker"), set a database password (save it
   somewhere — you won't need it for the app, but it's good practice to keep it),
   and pick the region closest to you.
4. Wait for the project to finish provisioning — usually under two minutes.

## 2. Run the setup script

Waypoint ships with one SQL file, `supabase/setup.sql`, that creates every table it
needs and locks them down so only you can read or write your own data.

1. In your new Supabase project, open **SQL Editor** in the left sidebar.
2. Click **New query**.
3. Open `supabase/setup.sql` from the Waypoint repository, copy the whole file, and
   paste it into the query editor.
4. Click **Run**.

You should see a success message. If you ever want to double-check it worked, open
**Table Editor** — you should see `tracks`, `topics`, `tasks`, and `topic_counts`
listed. It also creates a private `attachments` bucket (for images/audio you attach
to a note), which shows up under **Storage**, not Table Editor. Only you can open
your files: the app shows them through links that stop working after an hour.
If you ran the script before December 2026, run it again: older versions made
this bucket public, so anyone with a file's link could open it.

The script is safe to run more than once, so if you update Waypoint later, just
paste the newest version of the file in and run it again. It brings an existing
database up to date — adding columns, indexes and helper functions — without
touching the tracks and tasks you've already written.

**Optional — link previews on paste:** pasting a bare URL into a note only turns
into a preview card (title, description, image) if `supabase/functions/link-preview`
is deployed. From the repository, with the [Supabase CLI](https://supabase.com/docs/guides/cli)
linked to your project: `supabase functions deploy link-preview --no-verify-jwt`.
It's stateless and needs no secrets. Skipping this just leaves pasted links as
plain links — nothing else in the app depends on it.

This function isn't tied to whoever's connected project it lives on — the app
calls it the same way regardless of which backend someone's using. If you're
running your own deployment of Waypoint (not just using it against your own
data), deploy it to the project behind `VITE_SUPABASE_URL` (or set
`VITE_LINK_PREVIEW_URL` to point at wherever you deployed it) so link previews
work for every visitor, including guest and Google Drive users, who have no
Supabase project of their own to deploy it to. Deploying it only to *your own*
bring-your-own project makes it work for you, in Supabase mode, and no one
else.

## 3. Get your project ID and anon key

1. In Supabase, open **Project Settings → General** and copy the **Project ID**
   (also called the project ref — a string like `qmhmosjgokreigmsaklx`). It's also
   the subdomain of your project URL: `https://<project-id>.supabase.co`.
2. Open **Project Settings → API Keys** and copy the **anon / public** key (a long
   string starting with `eyJ...`, or `sb_publishable_...` on newer projects). This
   key is safe to use in a browser app — it only grants the access your row-level
   security policies allow, which is: you can only ever see your own rows.

Do **not** use the `service_role` / secret key here — that key bypasses all
security rules and should never be pasted into a client app.

## 4. Connect Waypoint

1. Open Waypoint. On first run it'll show **Connect your Supabase project**.
2. Paste in the Project ID and anon key from step 3. Waypoint builds the full
   project URL for you.
3. Click **Connect**. Waypoint checks that it can reach your project and that the
   setup script ran successfully before saving anything.
4. You'll land on the sign-up screen — create an account (this is your own
   account, inside your own Supabase project, separate from your Supabase login).

That's it. Your Project ID and anon key are saved only in your browser — Waypoint
never sends them anywhere else, and every device you use (phone, laptop) just
needs the same project ID and key to see the same data.

## Using more than one device

To use Waypoint on your phone as well as your laptop, open Waypoint on the phone and go
through the same **Connect your Supabase project** step with the same project ID
and anon key. Then log in with the same account. Both devices now read and write
the same Supabase project, so changes sync automatically.
