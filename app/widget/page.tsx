import { TodayWidget } from "@/components/today-widget";

// Mobile widget view at /widget, outside the app nav. Data comes later (backend).
export default function WidgetPage() {
  return (
    <main className="mx-auto min-h-screen max-w-sm p-4">
      <TodayWidget />
    </main>
  );
}
