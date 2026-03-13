export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

export type UserRole = "viewer" | "owner" | "admin";

export interface Database {
  public: {
    Tables: {
      profiles: {
        Row: {
          id: string;
          email: string;
          display_name: string;
          slug: string;
          avatar_url: string | null;
          is_approved: boolean;
          role: UserRole;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id: string;
          email: string;
          display_name: string;
          slug: string;
          avatar_url?: string | null;
          is_approved?: boolean;
          role?: UserRole;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          email?: string;
          display_name?: string;
          slug?: string;
          avatar_url?: string | null;
          is_approved?: boolean;
          role?: UserRole;
          updated_at?: string;
        };
      };
      tastebooks: {
        Row: {
          id: string;
          owner_id: string;
          title: string;
          description: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          owner_id: string;
          title: string;
          description?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          title?: string;
          description?: string | null;
          updated_at?: string;
        };
      };
      restaurants: {
        Row: {
          id: string;
          tastebook_id: string;
          name: string;
          image_url: string | null;
          address: string | null;
          google_maps_url: string | null;
          website: string | null;
          notes: string | null;
          visit_count: number;
          last_visited_at: string | null;
          is_favorite: boolean;
          is_closed: boolean;
          rating_overall: number;
          rating_cuisine: number;
          rating_service: number;
          rating_ambiance: number;
          rating_price: number;
          archived_at: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          tastebook_id: string;
          name: string;
          image_url?: string | null;
          address?: string | null;
          google_maps_url?: string | null;
          website?: string | null;
          notes?: string | null;
          visit_count?: number;
          last_visited_at?: string | null;
          is_favorite?: boolean;
          is_closed?: boolean;
          rating_overall: number;
          rating_cuisine: number;
          rating_service: number;
          rating_ambiance: number;
          rating_price: number;
          archived_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          name?: string;
          image_url?: string | null;
          address?: string | null;
          google_maps_url?: string | null;
          website?: string | null;
          notes?: string | null;
          visit_count?: number;
          last_visited_at?: string | null;
          is_favorite?: boolean;
          is_closed?: boolean;
          rating_overall?: number;
          rating_cuisine?: number;
          rating_service?: number;
          rating_ambiance?: number;
          rating_price?: number;
          archived_at?: string | null;
          updated_at?: string;
        };
      };
      cuisine_categories: {
        Row: {
          id: string;
          name: string;
          created_by: string | null;
        };
        Insert: {
          id?: string;
          name: string;
          created_by?: string | null;
        };
        Update: {
          name?: string;
        };
      };
      style_categories: {
        Row: {
          id: string;
          name: string;
        };
        Insert: {
          id?: string;
          name: string;
        };
        Update: {
          name?: string;
        };
      };
      tags: {
        Row: {
          id: string;
          name: string;
        };
        Insert: {
          id?: string;
          name: string;
        };
        Update: {
          name?: string;
        };
      };
      restaurant_cuisines: {
        Row: {
          restaurant_id: string;
          cuisine_id: string;
        };
        Insert: {
          restaurant_id: string;
          cuisine_id: string;
        };
        Update: {
          restaurant_id?: string;
          cuisine_id?: string;
        };
      };
      restaurant_styles: {
        Row: {
          restaurant_id: string;
          style_id: string;
        };
        Insert: {
          restaurant_id: string;
          style_id: string;
        };
        Update: {
          restaurant_id?: string;
          style_id?: string;
        };
      };
      restaurant_tags: {
        Row: {
          restaurant_id: string;
          tag_id: string;
        };
        Insert: {
          restaurant_id: string;
          tag_id: string;
        };
        Update: {
          restaurant_id?: string;
          tag_id?: string;
        };
      };
    };
    Views: Record<string, never>;
    Functions: Record<string, never>;
    Enums: {
      user_role: UserRole;
    };
  };
}
