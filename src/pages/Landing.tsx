import { useEffect, useRef, useState, type ReactNode } from "react";
import { Link } from "react-router-dom";
import { SiteFooter, SiteHeader } from "../components/SiteChrome";
import { useInstallPrompt } from "../hooks/useInstallPrompt";

// Page-local look: a quiet, paper-like page that reads like the notes app
// it sells. Warm off-white in light mode, near-black in dark, hairline
// borders, a serif for headlines, and ink-colored buttons. The app's blue
// and teal show up only as small accents. Motion is slow and soft, and all
// of it is skipped for people who ask for reduced motion.
const css = `
.lp {
  --background: #fbfaf7;
  --foreground: #1c1b19;
  --card: #ffffff;
  --muted: #f3f1ec;
  --accent: #f3f1ec;
  --border: #e9e6df;
  --muted-foreground: #6f6c66;
  --lp-ink: #1c1b19;
  --lp-ink-fg: #fbfaf7;
  --lp-glow-a: rgba(91, 157, 255, 0.18);
  --lp-glow-b: rgba(45, 212, 191, 0.14);
  --lp-shadow: 0 1px 2px rgba(28, 27, 25, 0.04), 0 24px 60px -24px rgba(28, 27, 25, 0.18);
  --lp-ease: cubic-bezier(0.22, 1, 0.36, 1);
}
.dark .lp {
  --background: #0b0b0c;
  --foreground: #ededee;
  --card: #131315;
  --muted: #18181b;
  --accent: #18181b;
  --border: #232327;
  --muted-foreground: #8f8f97;
  --lp-ink: #ededee;
  --lp-ink-fg: #0b0b0c;
  --lp-glow-a: rgba(91, 157, 255, 0.16);
  --lp-glow-b: rgba(45, 212, 191, 0.10);
  --lp-shadow: 0 0 0 1px rgba(255, 255, 255, 0.04), 0 30px 70px -28px rgba(0, 0, 0, 0.9);
}
.lp { color: var(--foreground); -webkit-font-smoothing: antialiased; }
.lp ::selection { background: color-mix(in srgb, var(--primary) 25%, transparent); }
.lp h1, .lp h2 { text-wrap: balance; }
.lp-serif { font-family: "Instrument Serif", ui-serif, Georgia, serif; font-weight: 400; letter-spacing: -0.01em; }
.lp-mono { font-family: ui-monospace, "SF Mono", "JetBrains Mono", Menlo, monospace; }

.lp-glow {
  position: absolute; inset: -10% -20% auto; height: 620px; pointer-events: none; z-index: 0;
  background:
    radial-gradient(40% 50% at 30% 40%, var(--lp-glow-a), transparent 70%),
    radial-gradient(35% 45% at 72% 30%, var(--lp-glow-b), transparent 70%);
  filter: blur(20px);
}

.lp-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: .5rem;
  border-radius: 999px; padding: .8rem 1.4rem; font-size: .95rem; font-weight: 600;
  transition: transform .35s var(--lp-ease), background-color .2s, border-color .2s, box-shadow .35s var(--lp-ease);
}
.lp-btn:active { transform: scale(.98); }
.lp-btn-ink { background: var(--lp-ink); color: var(--lp-ink-fg); }
.lp-btn-ink:hover { transform: translateY(-1px); box-shadow: 0 10px 24px -10px rgba(0,0,0,.35); }
.lp-btn-ghost { border: 1px solid var(--border); background: var(--card); }
.lp-btn-ghost:hover { border-color: color-mix(in srgb, var(--foreground) 25%, var(--border)); transform: translateY(-1px); }
.lp-btn .lp-arrow { transition: transform .35s var(--lp-ease); }
.lp-btn:hover .lp-arrow { transform: translateX(3px); }

.lp-window { box-shadow: var(--lp-shadow); }

.lp-check { transition: background-color .4s var(--lp-ease), border-color .4s var(--lp-ease); }
.lp-check svg { stroke-dasharray: 16; stroke-dashoffset: 16; transition: stroke-dashoffset .45s var(--lp-ease) .1s; }
.lp-check.on svg { stroke-dashoffset: 0; }
.lp-strike { background: linear-gradient(currentColor, currentColor) no-repeat 0 55% / 0 1px; transition: background-size .6s var(--lp-ease), color .4s; }
.lp-strike.on { background-size: 100% 1px; }
.lp-caret { display: inline-block; width: 1.5px; height: 1em; margin-left: 1px; vertical-align: -.15em; background: var(--primary); animation: lp-blink 1s steps(1) infinite; }
@keyframes lp-blink { 50% { opacity: 0; } }

.lp-toast { opacity: 0; transform: translateY(6px); transition: opacity .6s var(--lp-ease), transform .6s var(--lp-ease); }
.lp-toast.on { opacity: 1; transform: none; }

.lp-here::after {
  content: ""; position: absolute; inset: -6px; border-radius: 999px;
  border: 1.5px solid var(--primary); opacity: .5; animation: lp-pulse 2.4s var(--lp-ease) infinite;
}
@keyframes lp-pulse { 0% { transform: scale(.6); opacity: .6; } 100% { transform: scale(1.6); opacity: 0; } }

.lp-line { transform-origin: top; }

.lp-tile { transition: background-color .3s; }
.lp-tile:hover { background: color-mix(in srgb, var(--muted) 60%, var(--card)); }
.lp-kbd {
  display: inline-flex; min-width: 1.6rem; height: 1.6rem; align-items: center; justify-content: center;
  border-radius: .4rem; border: 1px solid var(--border); border-bottom-width: 2px;
  background: var(--card); padding: 0 .35rem; font-size: .75rem; font-weight: 600;
}

@media (prefers-reduced-motion: no-preference) {
  .lp-reveal { opacity: 0; transform: translateY(18px); filter: blur(4px);
    transition: opacity 1s var(--lp-ease), transform 1s var(--lp-ease), filter 1s var(--lp-ease); }
  .lp-reveal.in { opacity: 1; transform: none; filter: none; }
  .lp-line { transform: scaleY(0); transition: transform 1.8s var(--lp-ease) .2s; }
  .in .lp-line, .lp-line.in { transform: scaleY(1); }
  .lp-trail-item { opacity: 0; transform: translateX(-8px); transition: opacity .8s var(--lp-ease), transform .8s var(--lp-ease); }
  .in .lp-trail-item { opacity: 1; transform: none; }
}
@media (prefers-reduced-motion: reduce) {
  .lp-caret, .lp-here::after { animation: none; }
}
`;

function prefersReducedMotion() {
  return typeof window !== "undefined" && window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
}

// Adds `in` once the element scrolls into view, which starts its CSS
// transition. Browsers without IntersectionObserver just show it.
function useInView<T extends HTMLElement>() {
  const ref = useRef<T>(null);
  const [inView, setInView] = useState(() => typeof IntersectionObserver === "undefined");

  useEffect(() => {
    const el = ref.current;
    if (!el || inView) return;
    const io = new IntersectionObserver(
      ([entry]) => {
        if (entry.isIntersecting) {
          setInView(true);
          io.disconnect();
        }
      },
      { threshold: 0.18, rootMargin: "0px 0px -40px 0px" },
    );
    io.observe(el);
    return () => io.disconnect();
  }, [inView]);

  return { ref, inView };
}

function Reveal({ children, className = "", delay = 0, as: Tag = "div" }: { children: ReactNode; className?: string; delay?: number; as?: "div" | "section" | "li" }) {
  const { ref, inView } = useInView<HTMLDivElement>();
  return (
    <Tag
      ref={ref as React.Ref<never>}
      className={`lp-reveal ${inView ? "in" : ""} ${className}`}
      style={{ transitionDelay: `${delay}ms` }}
    >
      {children}
    </Tag>
  );
}

function Arrow() {
  return (
    <svg className="lp-arrow" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M3 8h10M9 4l4 4-4 4" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function CheckMark() {
  return (
    <svg width="11" height="11" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2.6" aria-hidden="true">
      <path d="m3.5 8.5 3 3 6-7" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

// ─── Hero demo: a day in Waypoint, played once ─────────────────────────

const PICKS = [
  { title: "Read chapter 4 — ownership", track: "Learn Rust" },
  { title: "Finish the borrow-checker exercises", track: "Learn Rust" },
  { title: "Sketch the CLI's argument parser", track: "Side project" },
];
const CLOSING_LINE = "Lifetimes finally clicked.";

function TodayDemo() {
  const reduced = prefersReducedMotion();
  const [done, setDone] = useState(reduced ? 2 : 0);
  const [typed, setTyped] = useState(reduced ? CLOSING_LINE.length : 0);
  const [saved, setSaved] = useState(reduced);
  const { ref, inView } = useInView<HTMLDivElement>();

  // Play the day once, the first time the demo comes into view.
  useEffect(() => {
    if (!inView || reduced) return;
    const timers: number[] = [];
    const at = (ms: number, fn: () => void) => timers.push(window.setTimeout(fn, ms));
    at(1100, () => setDone(1));
    at(2000, () => setDone(2));
    for (let i = 1; i <= CLOSING_LINE.length; i++) at(2900 + i * 55, () => setTyped(i));
    at(2900 + CLOSING_LINE.length * 55 + 700, () => setSaved(true));
    return () => timers.forEach(clearTimeout);
  }, [inView, reduced]);

  const today = new Date().toLocaleDateString(undefined, { weekday: "long", month: "long", day: "numeric" });

  return (
    <div ref={ref} aria-hidden="true" className="lp-window relative overflow-hidden rounded-[1.4rem] border border-border bg-card text-left">
      {/* window bar */}
      <div className="flex items-center gap-1.5 border-b border-border px-4 py-3">
        <span className="h-2.5 w-2.5 rounded-full bg-border" />
        <span className="h-2.5 w-2.5 rounded-full bg-border" />
        <span className="h-2.5 w-2.5 rounded-full bg-border" />
        <span className="ml-3 text-xs text-muted-foreground">waypoint</span>
      </div>

      <div className="px-6 pb-7 pt-6 sm:px-9 sm:pt-8">
        <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">{today}</p>
        <h3 className="lp-serif mt-1 text-4xl">Today</h3>
        <p className="mt-1 text-sm text-muted-foreground">{done} of 3 done</p>

        <ul className="mt-5">
          {PICKS.map((p, i) => {
            const on = i < done;
            return (
              <li key={p.title} className="flex items-start gap-3 border-b border-border py-3.5 last:border-0">
                <span
                  className={`lp-check mt-0.5 flex h-[18px] w-[18px] shrink-0 items-center justify-center rounded-full border-[1.5px] ${
                    on ? "on border-teal bg-teal text-white" : "border-muted-foreground/40"
                  }`}
                >
                  <CheckMark />
                </span>
                <div className="min-w-0">
                  <p className={`lp-strike text-[15px] leading-snug ${on ? "on text-muted-foreground" : ""}`}>{p.title}</p>
                  <p className="mt-0.5 text-xs text-muted-foreground">{p.track}</p>
                </div>
              </li>
            );
          })}
        </ul>

        <div className="mt-6 rounded-2xl bg-muted px-4 py-3.5">
          <p className="text-xs font-medium text-muted-foreground">Close the day — what moved?</p>
          <p className="mt-1.5 min-h-[1.5rem] text-[15px]">
            {CLOSING_LINE.slice(0, typed)}
            {!saved && <span className="lp-caret" />}
          </p>
        </div>

        <p className={`lp-toast mt-3 flex items-center gap-2 text-xs text-muted-foreground ${saved ? "on" : ""}`}>
          <span className="h-1.5 w-1.5 rounded-full bg-teal" />
          Added to the trail of <span className="font-medium text-foreground">Learn Rust</span>
        </p>
      </div>
    </div>
  );
}

// ─── The trail ─────────────────────────────────────────────────────────

const TRAIL = [
  { date: "Oct 28", line: "Lifetimes finally clicked." },
  { date: "Oct 27", line: "Rewrote the parser without a single clone." },
  { date: "Oct 24", line: "Read ch. 4 twice. Borrowing still fuzzy." },
  { date: "Oct 12", line: "Started. Installed rustup, said hello." },
];

function Trail() {
  const { ref, inView } = useInView<HTMLDivElement>();
  return (
    <div ref={ref} className={`relative ${inView ? "in" : ""}`}>
      <div className="lp-line absolute bottom-3 left-[7px] top-3 w-px bg-gradient-to-b from-primary/0 via-border to-border" />
      <div className="lp-line absolute left-[7px] top-3 h-[34%] w-px bg-gradient-to-b from-transparent to-primary/60" />

      <ol className="relative space-y-7">
        <li className="lp-trail-item flex gap-5" style={{ transitionDelay: "150ms" }}>
          <span className="relative mt-1 flex h-[15px] w-[15px] shrink-0 items-center justify-center rounded-full border border-border bg-background">
            <span className="h-1.5 w-1.5 rounded-full bg-muted-foreground/50" />
          </span>
          <div>
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">Headed to</p>
            <p className="lp-serif mt-1 text-2xl">Ship a small Rust CLI</p>
          </div>
        </li>

        <li className="lp-trail-item flex gap-5 opacity-60" style={{ transitionDelay: "300ms" }}>
          <span className="mt-1.5 h-[15px] w-[15px] shrink-0" />
          <p className="text-sm text-muted-foreground">Ahead · Error handling · Packaging</p>
        </li>

        <li className="lp-trail-item flex gap-5" style={{ transitionDelay: "450ms" }}>
          <span className="lp-here relative mt-1 h-[15px] w-[15px] shrink-0 rounded-full bg-primary" />
          <div>
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-primary">You are here</p>
            <p className="mt-1 text-[15px] font-medium">Ownership & borrowing</p>
          </div>
        </li>

        {TRAIL.map((t, i) => (
          <li key={t.date} className="lp-trail-item flex gap-5" style={{ transitionDelay: `${600 + i * 140}ms` }}>
            <span className="mt-1.5 flex h-[15px] w-[15px] shrink-0 items-center justify-center">
              <span className="h-[7px] w-[7px] rounded-full border border-muted-foreground/50 bg-background" />
            </span>
            <div className="flex flex-1 items-baseline gap-4 border-b border-border pb-4">
              <span className="w-12 shrink-0 text-xs tabular-nums text-muted-foreground">{t.date}</span>
              <p className="lp-serif text-xl italic leading-snug">“{t.line}”</p>
            </div>
          </li>
        ))}
      </ol>
    </div>
  );
}

// ─── Small things ──────────────────────────────────────────────────────

const TILES: { title: string; body: string; demo: ReactNode }[] = [
  {
    title: "Quick add",
    body: "Press C anywhere. Dates, repeats, priority and track are read out of the line.",
    demo: (
      <div className="flex items-center gap-2">
        <span className="lp-kbd">C</span>
        <span className="lp-mono truncate text-xs text-muted-foreground">
          read ch 4 <span className="text-primary">friday</span> <span className="text-teal">!high #rust</span>
        </span>
      </div>
    ),
  },
  {
    title: "Linked notes",
    body: "Write [[Title]] to link a note, task or track. Every note shows what links back.",
    demo: (
      <p className="text-sm">
        see{" "}
        <span className="rounded bg-primary/10 px-1 text-primary">[[Ownership]]</span> before{" "}
        <span className="rounded bg-primary/10 px-1 text-primary">[[Lifetimes]]</span>
      </p>
    ),
  },
  {
    title: "Flashcards from notes",
    body: "Any line with question :: answer becomes a card, reviewed on a gentle schedule.",
    demo: (
      <p className="lp-mono truncate text-xs">
        Who owns a String? <span className="text-primary">::</span> <span className="text-muted-foreground">its binding</span>
      </p>
    ),
  },
  {
    title: "Focus timer",
    body: "Start a block on any task. It keeps running across pages and logs the time.",
    demo: (
      <div className="flex items-center gap-3">
        <svg width="28" height="28" viewBox="0 0 36 36" aria-hidden="true">
          <circle cx="18" cy="18" r="15" fill="none" stroke="var(--border)" strokeWidth="3" />
          <circle cx="18" cy="18" r="15" fill="none" stroke="var(--teal)" strokeWidth="3" strokeLinecap="round" strokeDasharray="94.2" strokeDashoffset="34" transform="rotate(-90 18 18)" />
        </svg>
        <span className="text-sm tabular-nums">16:04</span>
      </div>
    ),
  },
  {
    title: "Search everything",
    body: "Tracks, topics, tasks and the words inside your notes, from one box.",
    demo: (
      <div className="flex items-center gap-1.5">
        <span className="lp-kbd">⌘</span>
        <span className="lp-kbd">K</span>
        <span className="ml-2 text-sm text-muted-foreground">borrow…</span>
      </div>
    ),
  },
  {
    title: "Import a whole plan",
    body: "Paste Markdown and a track, its topics and tasks appear in one go.",
    demo: (
      <p className="lp-mono truncate text-xs text-muted-foreground">
        <span className="text-foreground"># Rust</span> / ## Ownership / - [ ] ch 4
      </p>
    ),
  },
];

const STORES = [
  { name: "This browser", body: "Try it as a guest. Nothing leaves your device." },
  { name: "Your Supabase", body: "Your own project, synced across every device." },
  { name: "Your Google Drive", body: "One file in a Waypoint folder. It can't see the rest." },
];

// The Android card: install the web app from the browser (no download, no
// "unknown source" warning, updates itself), with the APK as the other way.
function AndroidCard() {
  const { available, canPrompt, installed, install } = useInstallPrompt();

  return (
    <div className="flex flex-col rounded-3xl border border-border bg-card p-7 sm:p-8">
      <h3 className="lp-serif text-3xl">Android</h3>
      <p className="mt-2 text-sm leading-relaxed text-muted-foreground">
        Install it straight from your browser: nothing to download, no security prompt, and it keeps
        itself up to date.
      </p>

      {available && (
        <div className="mt-5">
          {installed ? (
            <span className="block rounded-full border border-border px-5 py-3 text-center text-sm text-muted-foreground">
              Installed — find Waypoint on your home screen
            </span>
          ) : canPrompt ? (
            <button type="button" onClick={() => void install()} className="lp-btn lp-btn-ink w-full">
              Install Waypoint
            </button>
          ) : (
            <span className="block rounded-full border border-border px-5 py-3 text-center text-sm text-muted-foreground">
              In Chrome: ⋮ menu → Install app
            </span>
          )}
        </div>
      )}

      <div className="mt-auto pt-6">
        <div className="border-t border-border pt-5">
          <p className="text-sm leading-relaxed text-muted-foreground">
            Prefer a regular app file? Download the APK and open it. If asked, allow installs from your
            browser for this one file.
          </p>
          <a href="/downloads/waypoint.apk" download="Waypoint.apk" className="lp-btn lp-btn-ghost mt-4 w-full">
            Download the APK
          </a>
        </div>
      </div>
    </div>
  );
}

export function Landing() {
  return (
    <div className="lp min-h-screen overflow-x-hidden bg-background">
      <style>{css}</style>

      <SiteHeader />

      {/* Hero */}
      <section className="relative px-5 pb-20 pt-14 sm:px-6 sm:pt-24">
        <div className="lp-glow" />
        <div className="relative z-10 mx-auto max-w-3xl text-center">
          <Reveal>
            <span className="inline-flex items-center gap-2 rounded-full border border-border bg-card/70 px-3.5 py-1.5 text-xs font-medium text-muted-foreground backdrop-blur">
              <span className="h-1.5 w-1.5 rounded-full bg-teal" />
              Pick three. Close the day.
            </span>
          </Reveal>
          <Reveal delay={100}>
            <h1 className="lp-serif mt-7 text-[3.2rem] leading-[1.02] sm:text-7xl md:text-[5.5rem]">
              A quiet place for
              <br />
              what you’re <em className="text-primary">learning</em>.
            </h1>
          </Reveal>
          <Reveal delay={220}>
            <p className="mx-auto mt-7 max-w-lg text-[17px] leading-relaxed text-muted-foreground">
              Notes, tasks and goals in one calm logbook. Each morning, pick three things. Each evening,
              write one line about what moved. That’s the whole ritual.
            </p>
          </Reveal>
          <Reveal delay={320}>
            <div className="mt-9 flex flex-col items-center justify-center gap-3 sm:flex-row">
              <Link to="/login" className="lp-btn lp-btn-ink">
                Start writing <Arrow />
              </Link>
              <a href="#download" className="lp-btn lp-btn-ghost">
                Get the app
              </a>
            </div>
            <p className="mt-4 text-xs text-muted-foreground">Free. No account needed to try it.</p>
          </Reveal>
        </div>

        <Reveal delay={450} className="relative z-10 mx-auto mt-16 max-w-xl sm:mt-20">
          <TodayDemo />
        </Reveal>
      </section>

      {/* The ritual */}
      <section className="px-5 py-20 sm:px-6 sm:py-28">
        <div className="mx-auto max-w-5xl">
          <Reveal className="max-w-xl">
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">How it works</p>
            <h2 className="lp-serif mt-3 text-4xl leading-tight sm:text-5xl">
              Less planning. <em className="text-muted-foreground">More moving.</em>
            </h2>
          </Reveal>

          <div className="mt-14 grid gap-px overflow-hidden rounded-3xl border border-border bg-border md:grid-cols-3">
            {[
              { n: "Morning", t: "Pick three", b: "Waypoint ranks what’s waiting — overdue, due soon, what matters. You choose up to three. Nothing more." },
              { n: "Day", t: "Do the work", b: "Open a task to see its notes in place, or start a focus block. Unfinished picks carry over, never vanish." },
              { n: "Evening", t: "Write one line", b: "What did you learn or get done? One sentence lands on its track and becomes part of the trail." },
            ].map((s, i) => (
              <Reveal key={s.n} delay={i * 120} className="bg-card p-8 sm:p-9">
                <p className="lp-serif text-lg italic text-muted-foreground">{s.n}</p>
                <h3 className="mt-6 text-xl font-semibold tracking-tight">{s.t}</h3>
                <p className="mt-2.5 text-[15px] leading-relaxed text-muted-foreground">{s.b}</p>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* The trail */}
      <section className="px-5 py-20 sm:px-6 sm:py-28">
        <div className="mx-auto grid max-w-5xl items-start gap-14 md:grid-cols-[1fr_1.15fr] md:gap-20">
          <Reveal className="md:sticky md:top-24">
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">The trail</p>
            <h2 className="lp-serif mt-3 text-4xl leading-tight sm:text-5xl">
              See how far
              <br />
              you’ve come.
            </h2>
            <p className="mt-5 max-w-sm text-[15px] leading-relaxed text-muted-foreground">
              Every track keeps its own trail: where it’s headed, the topics ahead, where you are now,
              and every line you’ve written on it — back to the day it started.
            </p>
            <p className="mt-5 max-w-sm text-[15px] leading-relaxed text-muted-foreground">
              No streaks to break. No guilt-red counters. Just a record of progress, in your own words.
            </p>
          </Reveal>
          <div className="rounded-3xl border border-border bg-card p-7 sm:p-10">
            <Trail />
          </div>
        </div>
      </section>

      {/* Small things */}
      <section className="px-5 py-20 sm:px-6 sm:py-28">
        <div className="mx-auto max-w-5xl">
          <Reveal className="max-w-xl">
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">Under the surface</p>
            <h2 className="lp-serif mt-3 text-4xl leading-tight sm:text-5xl">
              Simple on top. <em className="text-muted-foreground">Deep when you need it.</em>
            </h2>
          </Reveal>
          <div className="mt-14 grid gap-px overflow-hidden rounded-3xl border border-border bg-border sm:grid-cols-2 lg:grid-cols-3">
            {TILES.map((t, i) => (
              <Reveal key={t.title} delay={(i % 3) * 100} className="lp-tile flex flex-col bg-card p-7">
                <div className="flex h-10 items-center">{t.demo}</div>
                <h3 className="mt-6 text-[15px] font-semibold">{t.title}</h3>
                <p className="mt-1.5 text-sm leading-relaxed text-muted-foreground">{t.body}</p>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Privacy */}
      <section className="px-5 py-20 sm:px-6 sm:py-28">
        <div className="mx-auto max-w-5xl text-center">
          <Reveal>
            <p className="text-xs font-medium uppercase tracking-[0.14em] text-muted-foreground">Private by design</p>
            <h2 className="lp-serif mx-auto mt-3 max-w-2xl text-4xl leading-tight sm:text-6xl">
              Your notes live where <em className="text-primary">you</em> put them.
            </h2>
            <p className="mx-auto mt-6 max-w-md text-[15px] leading-relaxed text-muted-foreground">
              There’s no Waypoint server holding your data. No ads, and nothing reading your notes.
            </p>
          </Reveal>
          <div className="mx-auto mt-12 grid max-w-4xl gap-4 text-left sm:grid-cols-3">
            {STORES.map((s, i) => (
              <Reveal key={s.name} delay={i * 110} className="rounded-2xl border border-border bg-card p-6">
                <div className="flex items-center gap-2">
                  <span className="h-1.5 w-1.5 rounded-full bg-teal" />
                  <h3 className="text-[15px] font-semibold">{s.name}</h3>
                </div>
                <p className="mt-2 text-sm leading-relaxed text-muted-foreground">{s.body}</p>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Download */}
      <section id="download" className="scroll-mt-6 px-5 py-20 sm:px-6 sm:py-28">
        <div className="mx-auto max-w-3xl">
          <Reveal className="text-center">
            <h2 className="lp-serif text-4xl sm:text-5xl">Take it with you.</h2>
            <p className="mx-auto mt-4 max-w-md text-[15px] text-muted-foreground">
              Works in any browser, and installs on your phone straight from here — no store account needed.
            </p>
          </Reveal>
          <div className="mt-12 grid gap-4 sm:grid-cols-2">
            <Reveal className="flex">
              <AndroidCard />
            </Reveal>
            <Reveal delay={120} className="flex">
              <div className="flex w-full flex-col rounded-3xl border border-border bg-card p-7 sm:p-8">
                <h3 className="lp-serif text-3xl">iPhone &amp; iPad</h3>
                <p className="mt-2 flex-1 text-sm leading-relaxed text-muted-foreground">
                  Apple only allows apps through its own channels, so install Waypoint from Safari: open
                  this page, tap Share, then <strong className="font-semibold text-foreground">Add to Home Screen</strong>. It
                  opens full-screen like a regular app.
                </p>
                <span className="mt-6 block rounded-full border border-border px-5 py-3 text-center text-sm text-muted-foreground">
                  Safari → Share → Add to Home Screen
                </span>
              </div>
            </Reveal>
          </div>
        </div>
      </section>

      {/* Closing */}
      <section className="relative overflow-hidden px-5 pb-24 pt-16 text-center sm:px-6 sm:pb-32">
        <div className="lp-glow" style={{ top: "10%" }} />
        <Reveal className="relative z-10">
          <h2 className="lp-serif text-5xl leading-none sm:text-7xl">
            Close the <em className="text-primary">day</em>.
          </h2>
          <p className="mx-auto mt-5 max-w-sm text-[15px] text-muted-foreground">
            Start as a guest in seconds. Bring your tracks with you when you sign up.
          </p>
          <Link to="/login" className="lp-btn lp-btn-ink mt-8">
            Start writing <Arrow />
          </Link>
        </Reveal>
      </section>

      <div className="border-t border-border">
        <SiteFooter />
      </div>
    </div>
  );
}
