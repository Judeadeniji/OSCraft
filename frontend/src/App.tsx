import { useEffect, useState, type ComponentType } from "react";
import {
  HardDrive,
  Layers,
  LayoutDashboard,
  Maximize2,
  ScanLine,
  Settings as SettingsIcon,
  ShieldCheck,
  SlidersHorizontal,
} from "lucide-react";
import { ThemeSwitch, type Theme } from "@/components/arc/theme-switch/theme-switch";
import { Tooltip } from "@/components/arc/tooltip/tooltip";
import { drives, formatGb } from "@/data/mock";
import type { PageId, PageProps } from "@/types/navigation";
import Overview from "@/pages/Overview";
import Drives from "@/pages/Drives";
import ExpandStorage from "@/pages/ExpandStorage";
import ResizeFilesystem from "@/pages/ResizeFilesystem";
import BtrfsPool from "@/pages/BtrfsPool";
import BootRecovery from "@/pages/BootRecovery";
import Settings from "@/pages/Settings";
import styles from "./App.module.css";

interface NavItem {
  id: PageId;
  label: string;
  icon: ComponentType<{ size?: number; strokeWidth?: number }>;
}

interface NavGroup {
  label: string;
  items: NavItem[];
}

const navGroups: NavGroup[] = [
  {
    label: "Storage",
    items: [
      { id: "overview", label: "Overview", icon: LayoutDashboard },
      { id: "drives", label: "Drives", icon: HardDrive },
      { id: "expand", label: "Expand storage", icon: Maximize2 },
      { id: "resize", label: "Resize filesystem", icon: SlidersHorizontal },
      { id: "btrfs", label: "Btrfs pool", icon: Layers },
    ],
  },
  {
    label: "System",
    items: [
      { id: "boot", label: "Boot & recovery", icon: ShieldCheck },
      { id: "settings", label: "Settings", icon: SettingsIcon },
    ],
  },
];

const pages: Record<PageId, ComponentType<PageProps>> = {
  overview: Overview,
  drives: Drives,
  expand: ExpandStorage,
  resize: ResizeFilesystem,
  btrfs: BtrfsPool,
  boot: BootRecovery,
  settings: Settings,
};

const totalCapacityGb = drives.reduce((sum, drive) => sum + drive.totalGb, 0);
const usedCapacityGb = drives.reduce(
  (sum, drive) =>
    sum +
    drive.partitions.reduce((used, partition) => used + (partition.usedGb ?? 0), 0),
  0,
);
const storagePercent = Math.round((usedCapacityGb / totalCapacityGb) * 100);

function initialTheme(): Theme {
  const stored = window.localStorage.getItem("oscraft-theme");
  if (stored === "light" || stored === "dark") return stored;
  if (window.matchMedia("(prefers-color-scheme: dark)").matches) return "dark";
  return "light";
}

function initialPage(): PageId {
  const hash = window.location.hash.replace("#", "");
  if (hash in pages) return hash as PageId;
  return "overview";
}

export default function App() {
  const [page, setPage] = useState<PageId>(initialPage);
  const [theme, setTheme] = useState<Theme>(initialTheme);

  useEffect(() => {
    document.documentElement.dataset.theme = theme;
  }, [theme]);

  const applyTheme = (next: Theme) => {
    setTheme(next);
    document.documentElement.dataset.theme = next;
    window.localStorage.setItem("oscraft-theme", next);
  };

  const handleThemeChange = (next: Theme) => {
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const doc = document as Document & {
      startViewTransition?: (callback: () => void) => void;
    };
    if (doc.startViewTransition && !reduced) {
      doc.startViewTransition(() => applyTheme(next));
    } else {
      applyTheme(next);
    }
  };

  const navigate = (next: PageId) => {
    setPage(next);
    window.location.hash = next === "overview" ? "" : next;
    window.scrollTo({ top: 0 });
  };

  const ActivePage = pages[page];

  return (
    <div className={styles.shell}>
      <aside className={styles.sidebar}>
        <div className={styles.brand}>
          <span className={styles.mark} aria-hidden="true">
            <ScanLine size={18} strokeWidth={2} />
          </span>
          <span className={styles.brandName}>OSCraft</span>
        </div>

        <nav className={styles.nav} aria-label="Main">
          {navGroups.map((group) => (
            <div key={group.label} className={styles.navGroup}>
              <span className={styles.navLabel}>{group.label}</span>
              {group.items.map((item) => {
                const Icon = item.icon;
                const active = page === item.id;
                return (
                  <button
                    key={item.id}
                    type="button"
                    className={`${styles.navItem} ${active ? styles.navItemActive : ""}`}
                    aria-current={active ? "page" : undefined}
                    onClick={() => navigate(item.id)}
                  >
                    <Icon size={15} strokeWidth={1.8} />
                    <span>{item.label}</span>
                  </button>
                );
              })}
            </div>
          ))}
        </nav>

        <div className={styles.machine}>
          <div className={styles.machineHead}>
            <span className={styles.machineDot} aria-hidden="true" />
            <span className={styles.machineName}>studio-linux</span>
          </div>
          <div className={styles.storage}>
            <span className={styles.storageValue}>
              {formatGb(usedCapacityGb)} of {formatGb(totalCapacityGb)} used
            </span>
            <div className={styles.storageTrack} aria-hidden="true">
              <span className={styles.storageFill} style={{ width: `${storagePercent}%` }} />
            </div>
          </div>
          <div className={styles.machineActions}>
            <Tooltip content="Changes are previewed until you confirm.">
              <span className={styles.dryRun} tabIndex={0}>
                <ShieldCheck size={13} strokeWidth={1.8} aria-hidden="true" />
                Dry run on
              </span>
            </Tooltip>
            <ThemeSwitch theme={theme} iconOnly onThemeChange={handleThemeChange} />
          </div>
        </div>
      </aside>

      <main className={styles.content}>
        <ActivePage onNavigate={navigate} />
      </main>
    </div>
  );
}
