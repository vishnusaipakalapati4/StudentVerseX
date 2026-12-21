-- Prevent privileged self-inserts and enforce group capacity inside the database.

DROP POLICY IF EXISTS "group_members_insert_self" ON public.group_members;
CREATE POLICY "group_members_insert_self"
  ON public.group_members FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND role = 'member'
    AND EXISTS (
      SELECT 1
      FROM public.study_groups sg
      WHERE sg.id = group_id
        AND (sg.is_public = TRUE OR sg.created_by = auth.uid())
    )
  );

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

  -- Allow the new-group trigger to add the creator as owner.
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
