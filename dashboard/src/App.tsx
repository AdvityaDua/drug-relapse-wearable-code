import { useEffect, useState, useRef } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import {
  Activity,
  LayoutDashboard,
  UsersRound,
  Settings2,
  LogOut,
  Menu,
  X,
  ChevronRight,
  ShieldCheck,
  FlaskConical,
  CalendarDays,
  MessageSquareText,
  BrainCircuit,
} from "lucide-react";
import { get, tokens, clearSession } from "./lib/api";
import { profileSchema } from "./lib/schemas";
import { Button } from "./components/ui/button";
import { Loading, ErrorState } from "./components/common";
import { AuthPage } from "./pages/auth";
import { Overview } from "./pages/overview";
import { Patients } from "./pages/patients";
import { PatientDetail } from "./pages/patient-detail";
import { Assistant } from "./pages/assistant";
import { EMAForms, NursingWorkspace } from "./pages/ema";
import { PredictionPage } from "./pages/predictions";
import { SettingsPage } from "./pages/settings";
function useRoute() {
  const [route, setRoute] = useState(
    window.location.hash.slice(1) || "/overview",
  );
  useEffect(() => {
    const cb = () => setRoute(window.location.hash.slice(1) || "/overview");
    window.addEventListener("hashchange", cb);
    return () => window.removeEventListener("hashchange", cb);
  }, []);
  return route;
}
export default function App() {
  const [signedIn, setSignedIn] = useState(!!tokens());
  const [mobile, setMobile] = useState(false);
  const [compact, setCompact] = useState(
    () => window.matchMedia("(max-width: 700px)").matches,
  );
  const sidebarRef = useRef<HTMLElement>(null);
  const menuRef = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    const media = window.matchMedia("(max-width: 700px)");
    const update = () => setCompact(media.matches);
    media.addEventListener("change", update);
    return () => media.removeEventListener("change", update);
  }, []);
  useEffect(() => {
    if (!mobile || !compact) return;
    const previous = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    sidebarRef.current?.querySelector<HTMLElement>("a,button")?.focus();
    const keydown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setMobile(false);
        return;
      }
      if (event.key !== "Tab") return;
      const items = Array.from(
        sidebarRef.current?.querySelectorAll<HTMLElement>(
          "a[href],button:not([disabled])",
        ) || [],
      );
      const first = items[0],
        last = items[items.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last?.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first?.focus();
      }
    };
    window.addEventListener("keydown", keydown);
    return () => {
      document.body.style.overflow = previous;
      window.removeEventListener("keydown", keydown);
      menuRef.current?.focus();
    };
  }, [mobile, compact]);
  const route = useRoute();
  const client = useQueryClient();
  useEffect(() => {
    const end = () => {
      setSignedIn(false);
      setMobile(false);
      client.clear();
    };
    window.addEventListener("session-ended", end);
    return () => window.removeEventListener("session-ended", end);
  }, [client]);
  useEffect(() => {
    setMobile(false);
    window.scrollTo(0, 0);
  }, [route]);
  const profile = useQuery({
    queryKey: ["profile"],
    queryFn: () => get("/api/auth/profile/", profileSchema),
    enabled: signedIn,
  });
  if (!signedIn)
    return (
      <AuthPage
        onLogin={() => {
          client.clear();
          setSignedIn(true);
        }}
      />
    );
  const patientMatch = route.match(/^\/patients\/(\d+)(?:\/(days|records))?$/);
  const isPatient = route.startsWith("/patients");
  const isNurse = profile.data?.role === "nurse";
  const name = profile.data
    ? `${profile.data.first_name} ${profile.data.last_name}`.trim() ||
      profile.data.email
    : "Doctor";
  const section = isPatient
    ? "Patients"
    : route === "/settings"
      ? "Settings"
      : route === "/predictions"
        ? "Predictions"
        : route === "/assistant"
          ? "Wellness assistant"
          : "Overview";
  return (
    <div className="app-shell">
      <a
        href="#main"
        className="skip-link"
        onClick={(e) => {
          e.preventDefault();
          document.getElementById("main")?.focus();
        }}
      >
        Skip to main content
      </a>
      {mobile && (
        <div className="mobile-scrim" onClick={() => setMobile(false)} />
      )}
      <aside
        ref={sidebarRef}
        id="workspace-navigation"
        inert={compact && !mobile}
        className={`sidebar ${mobile ? "sidebar-open" : ""}`}
      >
        <a href="#/overview" className="brand">
          <span className="brand-icon">
            <Activity />
          </span>
          nudge<span className="brand-period">.</span>
        </a>
        <div className="workspace-label">
          <span className="workspace-dot" />
          Clinical workspace
        </div>
        <span className="nav-label">WORKSPACE</span>
        <nav aria-label="Main navigation">
          {[
            { href: "/overview", label: "Overview", Icon: LayoutDashboard },
            { href: "/patients", label: "Patients", Icon: UsersRound },
            { href: "/predictions", label: "Predictions", Icon: BrainCircuit },
            {
              href: "/assistant",
              label: "Wellness assistant",
              Icon: MessageSquareText,
            },
            { href: "/ema", label: "EMA forms", Icon: CalendarDays },
            { href: "/settings", label: "Settings", Icon: Settings2 },
          ]
            .filter((item) => !isNurse || item.href === "/patients")
            .map(({ href, label, Icon }) => (
              <a
                key={href}
                href={`#${href}`}
                className={
                  (href === "/patients" ? isPatient : route === href)
                    ? "nav-item active"
                    : "nav-item"
                }
                aria-current={
                  (href === "/patients" ? isPatient : route === href)
                    ? "page"
                    : undefined
                }
              >
                <Icon size={18} />
                {label}
              </a>
            ))}
        </nav>
        <div className="sidebar-study">
          <FlaskConical size={20} />
          <h3>Research in progress</h3>
          <p>
            Explore historical research data while clinical validation
            continues.
          </p>
          <span className="study-pill">Research use only</span>
        </div>
        <div className="sidebar-user">
          <div className="avatar">{name[0]?.toUpperCase()}</div>
          <div className="min-w-0">
            <strong className="truncate block">{name}</strong>
            <span>Clinical team</span>
          </div>
          <Button
            variant="ghost"
            size="icon"
            aria-label="Sign out"
            onClick={clearSession}
          >
            <LogOut />
          </Button>
        </div>
      </aside>
      <div className="app-body">
        <header className="topbar">
          <div className="flex items-center gap-3">
            <Button
              variant="ghost"
              size="icon"
              className="mobile-toggle"
              ref={menuRef}
              aria-expanded={mobile}
              aria-controls="workspace-navigation"
              aria-label={mobile ? "Close navigation" : "Open navigation"}
              onClick={() => setMobile(!mobile)}
            >
              {mobile ? <X /> : <Menu />}
            </Button>
            <span className="muted">Workspace</span>
            <ChevronRight size={14} />
            <span>{section}</span>
            {patientMatch && (
              <>
                <ChevronRight size={14} />
                <span className="muted">Patient #{patientMatch[1]}</span>
              </>
            )}
          </div>
          <div className="topbar-right">
            <span>
              <ShieldCheck size={15} />{" "}
              {isNurse ? "Nursing access" : "Doctor access"}
            </span>
            <span className="avatar avatar-small">
              {name[0]?.toUpperCase()}
            </span>
          </div>
        </header>
        <main id="main" tabIndex={-1}>
          {profile.isLoading ? (
            <Loading />
          ) : profile.error ? (
            <ErrorState error={profile.error} retry={profile.refetch} />
          ) : isNurse ? (
            <NursingWorkspace />
          ) : route === "/ema" ? (
            <EMAForms />
          ) : patientMatch ? (
            <PatientDetail
              id={Number(patientMatch[1])}
              initialTab={
                patientMatch[2] === "days"
                  ? "days"
                  : patientMatch[2] === "records"
                    ? "records"
                    : "summary"
              }
            />
          ) : route === "/patients" ? (
            <Patients />
          ) : route === "/predictions" ? (
            <PredictionPage />
          ) : route === "/assistant" ? (
            <Assistant />
          ) : route === "/settings" ? (
            <SettingsPage profile={profile.data!} />
          ) : route === "/overview" ? (
            <Overview name={name} />
          ) : (
            <div className="empty">
              <h1>Page not found</h1>
              <a href="#/overview">Return to overview</a>
            </div>
          )}
        </main>
        <footer className="app-footer">
          <span>Nudge Band · Clinical research</span>
          <span>Observations support clinical judgment.</span>
        </footer>
      </div>
    </div>
  );
}
