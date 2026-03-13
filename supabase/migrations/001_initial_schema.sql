-- Tastebook Initial Schema

-- Enum for user roles
CREATE TYPE public.user_role AS ENUM ('viewer', 'owner', 'admin');

-- Profiles table
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text NOT NULL,
  display_name text NOT NULL,
  slug text NOT NULL UNIQUE,
  avatar_url text,
  is_approved boolean NOT NULL DEFAULT false,
  role public.user_role NOT NULL DEFAULT 'viewer',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Tastebooks table
CREATE TABLE public.tastebooks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Restaurants table
CREATE TABLE public.restaurants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tastebook_id uuid NOT NULL REFERENCES public.tastebooks(id) ON DELETE CASCADE,
  name text NOT NULL,
  image_url text,
  address text,
  google_maps_url text,
  website text,
  notes text,
  visit_count integer NOT NULL DEFAULT 0,
  last_visited_at date,
  is_favorite boolean NOT NULL DEFAULT false,
  is_closed boolean NOT NULL DEFAULT false,
  rating_overall smallint NOT NULL CHECK (rating_overall BETWEEN 1 AND 5),
  rating_cuisine smallint NOT NULL CHECK (rating_cuisine BETWEEN 1 AND 5),
  rating_service smallint NOT NULL CHECK (rating_service BETWEEN 1 AND 5),
  rating_ambiance smallint NOT NULL CHECK (rating_ambiance BETWEEN 1 AND 5),
  rating_price smallint NOT NULL CHECK (rating_price BETWEEN 1 AND 5),
  archived_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Cuisine categories
CREATE TABLE public.cuisine_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  created_by uuid REFERENCES public.profiles(id)
);

-- Style categories
CREATE TABLE public.style_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE
);

-- Tags
CREATE TABLE public.tags (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE
);

-- Join tables
CREATE TABLE public.restaurant_cuisines (
  restaurant_id uuid NOT NULL REFERENCES public.restaurants(id) ON DELETE CASCADE,
  cuisine_id uuid NOT NULL REFERENCES public.cuisine_categories(id) ON DELETE CASCADE,
  PRIMARY KEY (restaurant_id, cuisine_id)
);

CREATE TABLE public.restaurant_styles (
  restaurant_id uuid NOT NULL REFERENCES public.restaurants(id) ON DELETE CASCADE,
  style_id uuid NOT NULL REFERENCES public.style_categories(id) ON DELETE CASCADE,
  PRIMARY KEY (restaurant_id, style_id)
);

CREATE TABLE public.restaurant_tags (
  restaurant_id uuid NOT NULL REFERENCES public.restaurants(id) ON DELETE CASCADE,
  tag_id uuid NOT NULL REFERENCES public.tags(id) ON DELETE CASCADE,
  PRIMARY KEY (restaurant_id, tag_id)
);

-- Indexes
CREATE INDEX idx_restaurants_tastebook ON public.restaurants(tastebook_id);
CREATE INDEX idx_restaurants_archived ON public.restaurants(archived_at);
CREATE INDEX idx_profiles_slug ON public.profiles(slug);
CREATE INDEX idx_tastebooks_owner ON public.tastebooks(owner_id);

-- Full text search index
ALTER TABLE public.restaurants ADD COLUMN fts tsvector
  GENERATED ALWAYS AS (
    setweight(to_tsvector('german', coalesce(name, '')), 'A') ||
    setweight(to_tsvector('german', coalesce(notes, '')), 'B')
  ) STORED;
CREATE INDEX idx_restaurants_fts ON public.restaurants USING gin(fts);

-- Updated_at trigger
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_updated_at_profiles BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_tastebooks BEFORE UPDATE ON public.tastebooks
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_restaurants BEFORE UPDATE ON public.restaurants
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- Auto-create profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, display_name, slug, role)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'display_name', split_part(NEW.email, '@', 1)),
    COALESCE(NEW.raw_user_meta_data->>'slug', replace(lower(split_part(NEW.email, '@', 1)), '.', '-')),
    'viewer'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Seed: Cuisine categories
INSERT INTO public.cuisine_categories (name) VALUES
  ('Afghanisch'), ('Afrikanisch'), ('Armenisch'), ('Asiatisch'),
  ('Burger & More'), ('Chinesisch'), ('Deutsch'), ('Fisch'),
  ('Französisch'), ('Fusion'), ('Georgisch'), ('Griechisch'),
  ('Indisch'), ('Indonesisch'), ('International'), ('Israelisch'),
  ('Italienisch'), ('Japanisch'), ('Karibisch'), ('Koreanisch'),
  ('Libanesisch'), ('Mediterran'), ('Mexikanisch'), ('Peruanisch'),
  ('Österreichisch'), ('Pakistanisch'), ('Persisch'), ('Portugiesisch'),
  ('Spanisch'), ('Brasilianisch'), ('Schweizerisch'), ('Sri Lankisch'),
  ('Steak'), ('Südafrikanisch'), ('Sushi & Fisch'), ('Syrisch'),
  ('Thailändisch'), ('Tibetanisch'), ('Türkisch'), ('Vietnamesisch');

-- Seed: Style categories
INSERT INTO public.style_categories (name) VALUES
  ('Restaurant'), ('Fine Dining'), ('Café'), ('Bar'),
  ('Street Food'), ('Imbiss');

-- Seed: Tags
INSERT INTO public.tags (name) VALUES
  ('Favorit'), ('Geheimtipp'), ('Date Spot'),
  ('Gruppenfreundlich'), ('Business Lunch');

-- RLS Policies
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tastebooks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.restaurants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cuisine_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.style_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tags ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.restaurant_cuisines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.restaurant_styles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.restaurant_tags ENABLE ROW LEVEL SECURITY;

-- Profiles: anyone can read, users can update own
CREATE POLICY "Profiles are publicly readable" ON public.profiles
  FOR SELECT USING (true);
CREATE POLICY "Users can update own profile" ON public.profiles
  FOR UPDATE USING (auth.uid() = id);

-- Tastebooks: anyone can read, approved owners can create
CREATE POLICY "Tastebooks are publicly readable" ON public.tastebooks
  FOR SELECT USING (true);
CREATE POLICY "Approved owners can create tastebooks" ON public.tastebooks
  FOR INSERT WITH CHECK (
    auth.uid() = owner_id
    AND EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND is_approved = true)
  );
CREATE POLICY "Owners can update own tastebooks" ON public.tastebooks
  FOR UPDATE USING (auth.uid() = owner_id);

-- Restaurants: public read (non-archived), owner can manage
CREATE POLICY "Restaurants are publicly readable" ON public.restaurants
  FOR SELECT USING (true);
CREATE POLICY "Owners can insert restaurants" ON public.restaurants
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.tastebooks t
      WHERE t.id = tastebook_id AND t.owner_id = auth.uid()
    )
  );
CREATE POLICY "Owners can update own restaurants" ON public.restaurants
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM public.tastebooks t
      WHERE t.id = tastebook_id AND t.owner_id = auth.uid()
    )
  );

-- Admin override policies
CREATE POLICY "Admins can do anything on profiles" ON public.profiles
  FOR ALL USING (
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
  );
CREATE POLICY "Admins can do anything on tastebooks" ON public.tastebooks
  FOR ALL USING (
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
  );
CREATE POLICY "Admins can do anything on restaurants" ON public.restaurants
  FOR ALL USING (
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
  );

-- Categories, styles, tags: public read, authenticated write
CREATE POLICY "Categories are publicly readable" ON public.cuisine_categories
  FOR SELECT USING (true);
CREATE POLICY "Authenticated users can add cuisines" ON public.cuisine_categories
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "Styles are publicly readable" ON public.style_categories
  FOR SELECT USING (true);
CREATE POLICY "Tags are publicly readable" ON public.tags
  FOR SELECT USING (true);

-- Join tables: public read, owners can manage
CREATE POLICY "Restaurant cuisines are publicly readable" ON public.restaurant_cuisines
  FOR SELECT USING (true);
CREATE POLICY "Owners can manage restaurant cuisines" ON public.restaurant_cuisines
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.restaurants r
      JOIN public.tastebooks t ON t.id = r.tastebook_id
      WHERE r.id = restaurant_id AND t.owner_id = auth.uid()
    )
  );

CREATE POLICY "Restaurant styles are publicly readable" ON public.restaurant_styles
  FOR SELECT USING (true);
CREATE POLICY "Owners can manage restaurant styles" ON public.restaurant_styles
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.restaurants r
      JOIN public.tastebooks t ON t.id = r.tastebook_id
      WHERE r.id = restaurant_id AND t.owner_id = auth.uid()
    )
  );

CREATE POLICY "Restaurant tags are publicly readable" ON public.restaurant_tags
  FOR SELECT USING (true);
CREATE POLICY "Owners can manage restaurant tags" ON public.restaurant_tags
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.restaurants r
      JOIN public.tastebooks t ON t.id = r.tastebook_id
      WHERE r.id = restaurant_id AND t.owner_id = auth.uid()
    )
  );

-- Storage bucket for restaurant images
INSERT INTO storage.buckets (id, name, public) VALUES ('restaurant-images', 'restaurant-images', true);

CREATE POLICY "Anyone can view restaurant images" ON storage.objects
  FOR SELECT USING (bucket_id = 'restaurant-images');
CREATE POLICY "Authenticated users can upload restaurant images" ON storage.objects
  FOR INSERT WITH CHECK (bucket_id = 'restaurant-images' AND auth.uid() IS NOT NULL);
CREATE POLICY "Users can update own restaurant images" ON storage.objects
  FOR UPDATE USING (bucket_id = 'restaurant-images' AND auth.uid() IS NOT NULL);
