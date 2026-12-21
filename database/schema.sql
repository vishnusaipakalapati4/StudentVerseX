-- StudentVerse X — Complete Database Schema (Consolidated)
-- Run migrations in order:
--   1. database/migrations/001_initial_schema.sql
--   2. database/migrations/002_storage_buckets.sql
-- Or paste this complete script into the Supabase SQL Editor.

-- See database/migrations/001_initial_schema.sql and
-- database/migrations/002_storage_buckets.sql for modular migration files.

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = timezone('utc', now());
  RETURN NEW;
END;
$$;

-- 1. Profiles
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL,
  full_name TEXT NOT NULL DEFAULT '',
  avatar_url TEXT,
  university TEXT DEFAULT '',
  degree TEXT DEFAULT '',
  academic_year TEXT DEFAULT '',
  bio TEXT DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_profiles_email ON public.profiles(email);
DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 2. User Settings
CREATE TABLE IF NOT EXISTS public.user_settings (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  theme TEXT NOT NULL DEFAULT 'light' CHECK (theme IN ('light', 'dark', 'system')),
  email_notifications BOOLEAN NOT NULL DEFAULT TRUE,
  deadline_reminders BOOLEAN NOT NULL DEFAULT TRUE,
  study_reminders BOOLEAN NOT NULL DEFAULT TRUE,
  group_updates BOOLEAN NOT NULL DEFAULT TRUE,
  reminder_hours_before INTEGER NOT NULL DEFAULT 24 CHECK (reminder_hours_before >= 1 AND reminder_hours_before <= 168),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
DROP TRIGGER IF EXISTS trg_user_settings_updated_at ON public.user_settings;
CREATE TRIGGER trg_user_settings_updated_at BEFORE UPDATE ON public.user_settings FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 3. Notes
CREATE TABLE IF NOT EXISTS public.notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  subject TEXT NOT NULL DEFAULT 'General',
  content TEXT NOT NULL DEFAULT '',
  is_bookmarked BOOLEAN NOT NULL DEFAULT FALSE,
  file_path TEXT,
  file_name TEXT,
  file_type TEXT,
  file_size BIGINT CHECK (file_size IS NULL OR file_size >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_notes_user_id ON public.notes(user_id);
CREATE INDEX IF NOT EXISTS idx_notes_user_subject ON public.notes(user_id, subject);
CREATE INDEX IF NOT EXISTS idx_notes_user_bookmarked ON public.notes(user_id, is_bookmarked);
CREATE INDEX IF NOT EXISTS idx_notes_updated_at ON public.notes(updated_at DESC);
DROP TRIGGER IF EXISTS trg_notes_updated_at ON public.notes;
CREATE TRIGGER trg_notes_updated_at BEFORE UPDATE ON public.notes FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4. Tasks
CREATE TABLE IF NOT EXISTS public.tasks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  description TEXT NOT NULL DEFAULT '',
  subject TEXT NOT NULL DEFAULT 'General',
  due_date TIMESTAMPTZ,
  priority TEXT NOT NULL DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high', 'urgent')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_progress', 'completed')),
  completed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_tasks_user_id ON public.tasks(user_id);
CREATE INDEX IF NOT EXISTS idx_tasks_user_status ON public.tasks(user_id, status);
CREATE INDEX IF NOT EXISTS idx_tasks_user_due_date ON public.tasks(user_id, due_date);
DROP TRIGGER IF EXISTS trg_tasks_updated_at ON public.tasks;
CREATE TRIGGER trg_tasks_updated_at BEFORE UPDATE ON public.tasks FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 5. Study Sessions
CREATE TABLE IF NOT EXISTS public.study_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  subject TEXT NOT NULL CHECK (char_length(trim(subject)) > 0),
  topic TEXT NOT NULL DEFAULT '',
  session_date DATE NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0 AND duration_minutes <= 1440),
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  CONSTRAINT chk_study_sessions_time_order CHECK (end_time > start_time)
);
CREATE INDEX IF NOT EXISTS idx_study_sessions_user_id ON public.study_sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_study_sessions_user_date ON public.study_sessions(user_id, session_date);
DROP TRIGGER IF EXISTS trg_study_sessions_updated_at ON public.study_sessions;
CREATE TRIGGER trg_study_sessions_updated_at BEFORE UPDATE ON public.study_sessions FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 6. Study Groups, Members & Resources
CREATE TABLE IF NOT EXISTS public.study_groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  subject TEXT NOT NULL DEFAULT 'General',
  description TEXT NOT NULL DEFAULT '',
  created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  max_members INTEGER NOT NULL DEFAULT 50 CHECK (max_members >= 2 AND max_members <= 500),
  is_public BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_study_groups_created_by ON public.study_groups(created_by);
CREATE INDEX IF NOT EXISTS idx_study_groups_subject ON public.study_groups(subject);
CREATE INDEX IF NOT EXISTS idx_study_groups_is_public ON public.study_groups(is_public);
DROP TRIGGER IF EXISTS trg_study_groups_updated_at ON public.study_groups;
CREATE TRIGGER trg_study_groups_updated_at BEFORE UPDATE ON public.study_groups FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.group_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.study_groups(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'moderator', 'member')),
  joined_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  CONSTRAINT uq_group_members_group_user UNIQUE (group_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_group_members_group_id ON public.group_members(group_id);
CREATE INDEX IF NOT EXISTS idx_group_members_user_id ON public.group_members(user_id);

CREATE TABLE IF NOT EXISTS public.group_resources (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.study_groups(id) ON DELETE CASCADE,
  shared_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  resource_type TEXT NOT NULL DEFAULT 'note' CHECK (resource_type IN ('note', 'link')),
  url TEXT,
  content TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_group_resources_group_id ON public.group_resources(group_id);
CREATE INDEX IF NOT EXISTS idx_group_resources_shared_by ON public.group_resources(shared_by);

CREATE OR REPLACE FUNCTION public.handle_new_study_group()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.group_members (group_id, user_id, role)
  VALUES (NEW.id, NEW.created_by, 'owner')
  ON CONFLICT (group_id, user_id) DO NOTHING;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_study_groups_add_owner ON public.study_groups;
CREATE TRIGGER trg_study_groups_add_owner AFTER INSERT ON public.study_groups FOR EACH ROW EXECUTE FUNCTION public.handle_new_study_group();

CREATE OR REPLACE FUNCTION public.is_group_member(target_group_id UUID, target_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.group_members WHERE group_id = target_group_id AND user_id = target_user_id);
$$;

CREATE OR REPLACE FUNCTION public.is_group_owner(target_group_id UUID, target_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.group_members WHERE group_id = target_group_id AND user_id = target_user_id AND role = 'owner');
$$;

-- 7. Notifications
CREATE TABLE IF NOT EXISTS public.notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  message TEXT NOT NULL,
  type TEXT NOT NULL DEFAULT 'system' CHECK (type IN ('deadline', 'study_reminder', 'group', 'system')),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  action_url TEXT,
  related_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON public.notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_user_read ON public.notifications(user_id, is_read);
CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_user_related_key ON public.notifications(user_id, related_key) WHERE related_key IS NOT NULL;

-- 8. AI Chat History
CREATE TABLE IF NOT EXISTS public.ai_chat_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id UUID NOT NULL DEFAULT gen_random_uuid(),
  role TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
  mode TEXT NOT NULL DEFAULT 'doubt' CHECK (mode IN ('doubt', 'explain', 'summarize', 'flashcards', 'practice')),
  subject TEXT NOT NULL DEFAULT 'General',
  content TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_ai_chat_user_id ON public.ai_chat_history(user_id);
CREATE INDEX IF NOT EXISTS idx_ai_chat_user_session ON public.ai_chat_history(user_id, session_id, created_at);

-- 9. Auth User Trigger
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name)
  VALUES (
    NEW.id,
    COALESCE(NEW.email, ''),
    COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(COALESCE(NEW.email, ''), '@', 1))
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_settings (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.notifications (user_id, title, message, type, action_url, related_key)
  VALUES (
    NEW.id,
    'Welcome to StudentVerse X',
    'Set up your academic profile, add your first subject notes, and plan your study week.',
    'system',
    '/app/dashboard',
    'welcome-v1'
  )
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 10. RLS
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.study_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.study_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_chat_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profiles_select_own_or_group_peers" ON public.profiles;
CREATE POLICY "profiles_select_own_or_group_peers" ON public.profiles FOR SELECT TO authenticated USING (auth.uid() = id OR EXISTS (SELECT 1 FROM public.group_members gm1 JOIN public.group_members gm2 ON gm1.group_id = gm2.group_id WHERE gm1.user_id = auth.uid() AND gm2.user_id = profiles.id));
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
CREATE POLICY "profiles_insert_own" ON public.profiles FOR INSERT TO authenticated WITH CHECK (auth.uid() = id);
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "user_settings_all_own" ON public.user_settings;
CREATE POLICY "user_settings_all_own" ON public.user_settings FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "notes_all_own" ON public.notes;
CREATE POLICY "notes_all_own" ON public.notes FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "tasks_all_own" ON public.tasks;
CREATE POLICY "tasks_all_own" ON public.tasks FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "study_sessions_all_own" ON public.study_sessions;
CREATE POLICY "study_sessions_all_own" ON public.study_sessions FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "study_groups_select_public_or_member" ON public.study_groups;
CREATE POLICY "study_groups_select_public_or_member" ON public.study_groups FOR SELECT TO authenticated USING (is_public = TRUE OR created_by = auth.uid() OR public.is_group_member(id, auth.uid()));
DROP POLICY IF EXISTS "study_groups_insert_authenticated" ON public.study_groups;
CREATE POLICY "study_groups_insert_authenticated" ON public.study_groups FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);
DROP POLICY IF EXISTS "study_groups_update_owner" ON public.study_groups;
CREATE POLICY "study_groups_update_owner" ON public.study_groups FOR UPDATE TO authenticated USING (auth.uid() = created_by OR public.is_group_owner(id, auth.uid())) WITH CHECK (auth.uid() = created_by OR public.is_group_owner(id, auth.uid()));
DROP POLICY IF EXISTS "study_groups_delete_owner" ON public.study_groups;
CREATE POLICY "study_groups_delete_owner" ON public.study_groups FOR DELETE TO authenticated USING (auth.uid() = created_by OR public.is_group_owner(id, auth.uid()));

DROP POLICY IF EXISTS "group_members_select_visible" ON public.group_members;
CREATE POLICY "group_members_select_visible" ON public.group_members FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_group_member(group_id, auth.uid()) OR EXISTS (SELECT 1 FROM public.study_groups sg WHERE sg.id = group_id AND sg.is_public = TRUE));
DROP POLICY IF EXISTS "group_members_insert_self" ON public.group_members;
CREATE POLICY "group_members_insert_self" ON public.group_members FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id AND role = 'member' AND EXISTS (SELECT 1 FROM public.study_groups sg WHERE sg.id = group_id AND (sg.is_public = TRUE OR sg.created_by = auth.uid())));
DROP POLICY IF EXISTS "group_members_delete_self_or_owner" ON public.group_members;
CREATE POLICY "group_members_delete_self_or_owner" ON public.group_members FOR DELETE TO authenticated USING (auth.uid() = user_id OR public.is_group_owner(group_id, auth.uid()));

CREATE OR REPLACE FUNCTION public.guard_group_member_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  target_group public.study_groups%ROWTYPE;
  current_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO target_group
  FROM public.study_groups
  WHERE id = NEW.group_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Study group not found';
  END IF;

  IF NEW.role = 'owner' AND NEW.user_id = target_group.created_by THEN
    RETURN NEW;
  END IF;

  IF NEW.role <> 'member' THEN
    RAISE EXCEPTION 'Only member role is allowed for self-join';
  END IF;

  IF NEW.user_id <> auth.uid() THEN
    RAISE EXCEPTION 'Users may only join as themselves';
  END IF;

  IF NOT target_group.is_public AND target_group.created_by <> auth.uid() THEN
    RAISE EXCEPTION 'Study group is not public';
  END IF;

  SELECT COUNT(*) INTO current_count
  FROM public.group_members
  WHERE group_id = NEW.group_id;

  IF current_count >= target_group.max_members THEN
    RAISE EXCEPTION 'Study group has reached its member limit';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_group_members_guard_insert ON public.group_members;
CREATE TRIGGER trg_group_members_guard_insert
  BEFORE INSERT ON public.group_members
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_group_member_insert();

DROP POLICY IF EXISTS "group_resources_select_members" ON public.group_resources;
CREATE POLICY "group_resources_select_members" ON public.group_resources FOR SELECT TO authenticated USING (public.is_group_member(group_id, auth.uid()));
DROP POLICY IF EXISTS "group_resources_insert_members" ON public.group_resources;
CREATE POLICY "group_resources_insert_members" ON public.group_resources FOR INSERT TO authenticated WITH CHECK (auth.uid() = shared_by AND public.is_group_member(group_id, auth.uid()));
DROP POLICY IF EXISTS "group_resources_delete_author_or_owner" ON public.group_resources;
CREATE POLICY "group_resources_delete_author_or_owner" ON public.group_resources FOR DELETE TO authenticated USING (auth.uid() = shared_by OR public.is_group_owner(group_id, auth.uid()));

DROP POLICY IF EXISTS "notifications_all_own" ON public.notifications;
CREATE POLICY "notifications_all_own" ON public.notifications FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "ai_chat_history_all_own" ON public.ai_chat_history;
CREATE POLICY "ai_chat_history_all_own" ON public.ai_chat_history FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- 11. Storage Buckets
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('note-documents', 'note-documents', FALSE, 10485760, ARRAY['application/pdf', 'text/plain', 'text/markdown', 'image/png', 'image/jpeg', 'image/webp'])
ON CONFLICT (id) DO NOTHING;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('avatars', 'avatars', TRUE, 5242880, ARRAY['image/png', 'image/jpeg', 'image/webp', 'image/gif'])
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "note_documents_select_own" ON storage.objects;
CREATE POLICY "note_documents_select_own" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'note-documents' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "note_documents_insert_own" ON storage.objects;
CREATE POLICY "note_documents_insert_own" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'note-documents' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "note_documents_update_own" ON storage.objects;
CREATE POLICY "note_documents_update_own" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'note-documents' AND (storage.foldername(name))[1] = auth.uid()::text) WITH CHECK (bucket_id = 'note-documents' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "note_documents_delete_own" ON storage.objects;
CREATE POLICY "note_documents_delete_own" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'note-documents' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatars_select_public" ON storage.objects;
CREATE POLICY "avatars_select_public" ON storage.objects FOR SELECT TO public USING (bucket_id = 'avatars');
DROP POLICY IF EXISTS "avatars_insert_own" ON storage.objects;
CREATE POLICY "avatars_insert_own" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "avatars_update_own" ON storage.objects;
CREATE POLICY "avatars_update_own" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text) WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "avatars_delete_own" ON storage.objects;
CREATE POLICY "avatars_delete_own" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

-- 12. Contact Page Submissions
CREATE TABLE IF NOT EXISTS public.contact_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  name TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  email TEXT NOT NULL CHECK (char_length(trim(email)) > 3),
  subject TEXT NOT NULL DEFAULT 'General Inquiry',
  message TEXT NOT NULL CHECK (char_length(trim(message)) > 0),
  status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'reviewed', 'resolved')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);
CREATE INDEX IF NOT EXISTS idx_contact_messages_created_at ON public.contact_messages(created_at DESC);
ALTER TABLE public.contact_messages ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "contact_messages_insert_public" ON public.contact_messages;
CREATE POLICY "contact_messages_insert_public" ON public.contact_messages FOR INSERT TO anon, authenticated WITH CHECK (char_length(trim(name)) > 0 AND char_length(trim(email)) > 3 AND char_length(trim(message)) > 0 AND (user_id IS NULL OR user_id = auth.uid()));
