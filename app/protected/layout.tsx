import { EnvVarWarning } from "@/components/env-var-warning";
import { AuthButton } from "@/components/auth-button";
import { ThemeSwitcher } from "@/components/theme-switcher";
import { LevelBadge } from "@/components/level-badge";
import { NavLink } from "@/components/nav-link";
import { hasEnvVars } from "@/lib/utils";
import Link from "next/link";
import { Suspense } from "react";

export default function ProtectedLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <main className="min-h-screen flex flex-col items-center">
      <nav className="sticky top-0 z-20 w-full flex justify-center border-b bg-background/70 backdrop-blur-md">
        <div className="w-full max-w-6xl flex justify-between items-center gap-4 h-16 px-5 text-sm">
          <div className="flex gap-1 items-center">
            <Link href="/protected" className="mr-4 flex items-center gap-2 text-base font-bold tracking-tight">
              <span aria-hidden className="size-2.5 rounded-full bg-primary shadow-glow" />
              Critique
            </Link>
            <NavLink href="/protected">Habits</NavLink>
            <NavLink href="/protected/tasks">Tasks</NavLink>
          </div>
          <div className="flex gap-3 items-center">
            <Suspense>
              <LevelBadge />
            </Suspense>
            <ThemeSwitcher />
            {hasEnvVars ? (
              <Suspense>
                <AuthButton />
              </Suspense>
            ) : (
              <EnvVarWarning />
            )}
          </div>
        </div>
      </nav>
      <div className="flex-1 w-full max-w-6xl px-5 py-8">
        {!hasEnvVars && (
          <p className="mb-6 rounded-xl border border-primary/30 bg-primary/5 px-4 py-2.5 text-sm text-muted-foreground">
            <span className="font-medium text-foreground">Demo mode:</span> sample data, nothing is saved. Add the
            Supabase env vars to use your own data.
          </p>
        )}
        <Suspense fallback={<p className="text-muted-foreground">Loading…</p>}>{children}</Suspense>
      </div>
    </main>
  );
}
