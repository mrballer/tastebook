"use client";

import { useState } from "react";
import Link from "next/link";
import { signup } from "./actions";
import { generateSlug } from "@/lib/slug";
import { Button, buttonVariants } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

export default function SignupPage() {
  const [slug, setSlug] = useState("");
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const [success, setSuccess] = useState(false);
  const [slugTaken, setSlugTaken] = useState(false);

  async function handleSubmit(formData: FormData) {
    setError("");
    setLoading(true);
    const result = await signup(formData);
    if (result.error) {
      setError(result.error);
      setLoading(false);
    } else {
      setSlugTaken(result.slugTaken === true);
      setSuccess(true);
    }
  }

  if (success) {
    return (
      <div className="flex min-h-[60vh] items-center justify-center">
        <Card className="w-full max-w-md">
          <CardContent className="space-y-4 p-6 text-center">
            <h2 className="text-xl font-semibold">Registrierung erfolgreich!</h2>
            <p className="text-muted-foreground">
              Sobald ein Admin dein Konto freigibt, kannst du dein Tastebook
              erstellen.
            </p>
            {slugTaken && (
              <p className="text-sm text-muted-foreground">
                Dein Wunsch-Link war schon vergeben. Wir haben dir einen leicht
                abgewandelten Link zugewiesen – du siehst ihn nach der
                Anmeldung in deinem Dashboard.
              </p>
            )}
            <Link href="/login" className={buttonVariants({})}>
              Zur Anmeldung
            </Link>
          </CardContent>
        </Card>
      </div>
    );
  }

  return (
    <div className="flex min-h-[60vh] items-center justify-center">
      <Card className="w-full max-w-md">
        <CardHeader>
          <CardTitle>Registrieren</CardTitle>
        </CardHeader>
        <CardContent>
          <form action={handleSubmit} className="space-y-4">
            <div className="space-y-2">
              <Label htmlFor="displayName">Anzeigename</Label>
              <Input
                id="displayName"
                name="displayName"
                onChange={(e) => {
                  if (!slug) setSlug(generateSlug(e.target.value));
                }}
                placeholder="Navid Kaya"
                required
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="slug">Dein Tastebook-Link</Label>
              <div className="flex items-center gap-1">
                <span className="text-sm text-muted-foreground">
                  tastebook/
                </span>
                <Input
                  id="slug"
                  name="slug"
                  value={slug}
                  onChange={(e) => setSlug(e.target.value)}
                  placeholder="navid-kaya"
                  required
                />
              </div>
            </div>
            <div className="space-y-2">
              <Label htmlFor="email">E-Mail</Label>
              <Input id="email" name="email" type="email" required />
            </div>
            <div className="space-y-2">
              <Label htmlFor="password">Passwort</Label>
              <Input
                id="password"
                name="password"
                type="password"
                minLength={6}
                required
              />
            </div>
            {error && <p className="text-sm text-red-500">{error}</p>}
            <Button type="submit" className="w-full" disabled={loading}>
              {loading ? "Wird registriert..." : "Registrieren"}
            </Button>
            <p className="text-center text-sm text-muted-foreground">
              Bereits ein Konto?{" "}
              <Link href="/login" className="underline">
                Anmelden
              </Link>
            </p>
          </form>
        </CardContent>
      </Card>
    </div>
  );
}
