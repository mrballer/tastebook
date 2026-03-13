"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { buttonVariants } from "@/components/ui/button";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import {
  LogOut,
  UtensilsCrossed,
  BookOpen,
  ChevronDown,
  Shield,
  Home,
} from "lucide-react";
import type { User } from "@supabase/supabase-js";

export function Header() {
  const [user, setUser] = useState<User | null>(null);
  const [profile, setProfile] = useState<{
    display_name: string;
    slug: string;
    role: string;
  } | null>(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const supabase = createClient();

  useEffect(() => {
    supabase.auth.getUser().then(({ data: { user } }) => {
      setUser(user);
      if (user) {
        supabase
          .from("profiles")
          .select("display_name, slug, role")
          .eq("id", user.id)
          .single()
          .then(({ data }) => setProfile(data));
      }
    });
  }, []);

  const handleSignOut = async () => {
    await supabase.auth.signOut();
    window.location.href = "/";
  };

  return (
    <header className="border-b border-border bg-card">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-4">
        <Link
          href="/"
          className="flex items-center gap-2 text-xl font-bold tracking-tight text-[var(--gold)]"
        >
          <BookOpen className="h-5 w-5" />
          tastebook
        </Link>

        <div className="flex items-center gap-3">
          <Link
            href="/"
            className="flex items-center gap-1.5 rounded-lg px-2.5 py-1.5 text-sm font-medium text-muted-foreground transition-colors hover:text-foreground"
          >
            <Home className="h-4 w-4" />
            <span className="hidden sm:inline">Tastebooks</span>
          </Link>
          {user && profile ? (
            <div className="relative">
              <button
                onClick={() => setMenuOpen(!menuOpen)}
                className="flex items-center gap-2 rounded-full px-3 py-1.5 text-sm text-foreground transition-colors hover:bg-white/10"
              >
                <Avatar className="h-7 w-7 ring-2 ring-[var(--gold)]/30">
                  <AvatarFallback className="bg-[var(--gold)]/20 text-xs font-semibold text-[var(--gold)]">
                    {profile.display_name
                      .split(" ")
                      .map((n) => n[0])
                      .join("")
                      .toUpperCase()}
                  </AvatarFallback>
                </Avatar>
                <span className="hidden font-medium text-foreground sm:inline">
                  {profile.display_name}
                </span>
                <ChevronDown className="h-3.5 w-3.5 text-foreground/60" />
              </button>
              {menuOpen && (
                <>
                  <div
                    className="fixed inset-0 z-40"
                    onClick={() => setMenuOpen(false)}
                  />
                  <div className="absolute right-0 z-50 mt-2 w-52 overflow-hidden rounded-xl border border-border/60 bg-card py-1 shadow-lg ring-1 ring-black/5 backdrop-blur-sm">
                    <Link
                      href={`/${profile.slug}`}
                      className="flex items-center gap-2.5 px-4 py-2.5 text-sm transition-colors hover:bg-muted"
                      onClick={() => setMenuOpen(false)}
                    >
                      <BookOpen className="h-4 w-4 text-muted-foreground" />
                      Mein Tastebook
                    </Link>
                    <Link
                      href="/dashboard"
                      className="flex items-center gap-2.5 px-4 py-2.5 text-sm transition-colors hover:bg-muted"
                      onClick={() => setMenuOpen(false)}
                    >
                      <UtensilsCrossed className="h-4 w-4 text-muted-foreground" />
                      Meine Restaurants
                    </Link>
                    {profile.role === "admin" && (
                      <Link
                        href="/admin"
                        className="flex items-center gap-2.5 px-4 py-2.5 text-sm transition-colors hover:bg-muted"
                        onClick={() => setMenuOpen(false)}
                      >
                        <Shield className="h-4 w-4 text-muted-foreground" />
                        Admin
                      </Link>
                    )}
                    <div className="my-1 border-t border-border/50" />
                    <button
                      onClick={handleSignOut}
                      className="flex w-full items-center gap-2.5 px-4 py-2.5 text-sm text-muted-foreground transition-colors hover:bg-muted hover:text-foreground"
                    >
                      <LogOut className="h-4 w-4" />
                      Abmelden
                    </button>
                  </div>
                </>
              )}
            </div>
          ) : (
            <div className="flex gap-2">
              <Link
                href="/login"
                className="rounded-lg px-3 py-1.5 text-sm font-medium text-foreground/80 transition-colors hover:text-foreground"
              >
                Anmelden
              </Link>
              <Link
                href="/signup"
                className="rounded-lg bg-[var(--gold)] px-3 py-1.5 text-sm font-medium text-white transition-colors hover:bg-[var(--gold)]/90"
              >
                Registrieren
              </Link>
            </div>
          )}
        </div>
      </div>
    </header>
  );
}
