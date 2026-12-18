import { createFileRoute } from '@tanstack/react-router'

export const Route = createFileRoute('/')({
  component: HomeComponent,
})

function HomeComponent() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center gap-4 p-8 text-center">
      <h1 className="text-3xl font-bold tracking-tight">OSCraft</h1>
      <p className="text-sm text-muted-foreground">
        Starter app — React, TanStack Router, Tailwind CSS v4.
      </p>
    </main>
  )
}
