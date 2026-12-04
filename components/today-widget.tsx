// Mobile widget view: a compact "today" card. Layout only for now.
// Backend: pass today's habits, next tasks and level in as props and replace the placeholders.
export function TodayWidget() {
  return (
    <div className="space-y-4 rounded-3xl border bg-card/80 p-5 shadow-sm">
      <header className="flex items-center justify-between">
        <h1 className="flex items-center gap-2 font-bold tracking-tight">
          <span aria-hidden className="size-2.5 rounded-full bg-primary shadow-glow" />
          Today
        </h1>
        {/* Level and XP go here. */}
      </header>
      <section aria-labelledby="widget-habits">
        <h2 id="widget-habits" className="mb-2 text-sm font-semibold text-muted-foreground">Habits</h2>
        {/* Today's habits go here. */}
        <p className="rounded-xl border border-dashed py-6 text-center text-sm text-muted-foreground/70">Coming soon</p>
      </section>
      <section aria-labelledby="widget-tasks">
        <h2 id="widget-tasks" className="mb-2 text-sm font-semibold text-muted-foreground">Next tasks</h2>
        {/* The next few open tasks go here. */}
        <p className="rounded-xl border border-dashed py-6 text-center text-sm text-muted-foreground/70">Coming soon</p>
      </section>
    </div>
  );
}
