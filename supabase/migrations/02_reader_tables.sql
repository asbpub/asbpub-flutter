-- =============================================================================
-- 02 — Reader tables: progress, highlights, notes, bookmarks
-- Re-runnable.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.reading_progress (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE NOT NULL,
    content_slug TEXT NOT NULL,
    chunk_key TEXT NOT NULL,
    paragraph_id TEXT NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE(user_id, content_slug)
);

CREATE TABLE IF NOT EXISTS public.highlights (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE NOT NULL,
    content_slug TEXT NOT NULL,
    chunk_key TEXT NOT NULL,
    paragraph_id TEXT NOT NULL,
    paragraph_version TEXT,
    start_offset INTEGER NOT NULL,
    end_offset INTEGER NOT NULL,
    color TEXT DEFAULT 'yellow',
    selected_text TEXT,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS public.notes (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE NOT NULL,
    content_slug TEXT NOT NULL,
    chunk_key TEXT NOT NULL,
    paragraph_id TEXT NOT NULL,
    highlight_id UUID REFERENCES public.highlights(id) ON DELETE CASCADE,
    note_text TEXT NOT NULL,
    is_private BOOLEAN DEFAULT true NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS public.bookmarks (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE NOT NULL,
    content_slug TEXT NOT NULL,
    chunk_key TEXT NOT NULL,
    paragraph_id TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE(user_id, content_slug, chunk_key, paragraph_id)
);
