import { useState } from "react";
import { Database, Info } from "lucide-react";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import { Select } from "@/components/arc/select/select";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Switch } from "@/components/arc/switch/switch";
import { PageHeader } from "@/components/PageHeader";
import type { PageProps } from "@/types/navigation";
import styles from "./Settings.module.css";

export default function Settings(_props: PageProps) {
  const [themeChoice, setThemeChoice] = useState("system");
  const [previewFirst, setPreviewFirst] = useState(true);
  const [autoBackup, setAutoBackup] = useState(true);
  const [keepActivity, setKeepActivity] = useState(true);
  const [scanOnLaunch, setScanOnLaunch] = useState(true);
  const [scanInterval, setScanInterval] = useState("15");

  return (
    <>
      <PageHeader
        title="Settings"
        description="Choose how OSCraft looks, scans, and protects your drives."
      />

      <div className={styles.layout}>
        <div className={styles.column}>
          <section className={styles.panel} aria-labelledby="appearance-title">
            <div className={styles.panelHead}>
              <h2 id="appearance-title">Appearance</h2>
              <p className={styles.panelDesc}>How OSCraft looks on this computer.</p>
            </div>
            <div className={styles.field}>
              <span className={styles.fieldLabel}>Theme</span>
              <SegmentedControl
                label="Theme"
                value={themeChoice}
                onValueChange={setThemeChoice}
                options={[
                  { value: "light", label: "Light" },
                  { value: "dark", label: "Dark" },
                  { value: "system", label: "System" },
                ]}
              />
              <span className={styles.fieldHint}>
                System follows your desktop appearance setting.
              </span>
            </div>
          </section>

          <section className={styles.panel} aria-labelledby="safety-title">
            <div className={styles.panelHead}>
              <h2 id="safety-title">Safety</h2>
              <p className={styles.panelDesc}>
                Defaults that keep changes reversible and visible.
              </p>
            </div>
            <div className={styles.toggleList}>
              <div className={styles.toggleRow}>
                <div>
                  <p className={styles.toggleTitle}>Preview changes first</p>
                  <p className={styles.toggleDesc}>
                    Show the full plan before anything is written to a drive.
                  </p>
                </div>
                <Switch
                  aria-label="Preview changes first"
                  checked={previewFirst}
                  onCheckedChange={setPreviewFirst}
                />
              </div>
              <div className={styles.toggleRow}>
                <div>
                  <p className={styles.toggleTitle}>Back up partition tables</p>
                  <p className={styles.toggleDesc}>
                    Save GPT and MBR headers before a change so they can be restored.
                  </p>
                </div>
                <Switch
                  aria-label="Back up partition tables"
                  checked={autoBackup}
                  onCheckedChange={setAutoBackup}
                />
              </div>
              <div className={styles.toggleRow}>
                <div>
                  <p className={styles.toggleTitle}>Keep activity log</p>
                  <p className={styles.toggleDesc}>
                    Remember recent scans, checks, and completed changes on this computer.
                  </p>
                </div>
                <Switch
                  aria-label="Keep activity log"
                  checked={keepActivity}
                  onCheckedChange={setKeepActivity}
                />
              </div>
            </div>
            <div className={styles.backupNote}>
              <span className={styles.noteIcon} aria-hidden="true">
                <Database size={16} strokeWidth={1.75} />
              </span>
              <div>
                <p>Latest backup saved yesterday</p>
                <span>GPT headers for Samsung SSD 990 PRO, 4 KiB.</span>
              </div>
              <Button variant="secondary" size="sm">
                Back up now
              </Button>
            </div>
          </section>

          <section className={styles.panel} aria-labelledby="scanning-title">
            <div className={styles.panelHead}>
              <h2 id="scanning-title">Scanning</h2>
              <p className={styles.panelDesc}>When OSCraft checks for drives and changes.</p>
            </div>
            <div className={styles.toggleRow}>
              <div>
                <p className={styles.toggleTitle}>Scan when OSCraft opens</p>
                <p className={styles.toggleDesc}>
                  Look for new drives and partition changes at launch.
                </p>
              </div>
              <Switch
                aria-label="Scan when OSCraft opens"
                checked={scanOnLaunch}
                onCheckedChange={setScanOnLaunch}
              />
            </div>
            <div className={styles.selectWrap}>
              <Select
                label="Rescan interval"
                value={scanInterval}
                onValueChange={setScanInterval}
                options={[
                  { value: "5", label: "Every 5 minutes" },
                  { value: "15", label: "Every 15 minutes" },
                  { value: "manual", label: "Only when I ask" },
                ]}
                description="Rescans only read drive information and never change anything."
              />
            </div>
          </section>

          <section className={styles.panel} aria-labelledby="about-title">
            <div className={styles.panelHead}>
              <h2 id="about-title">About</h2>
              <p className={styles.panelDesc}>Version and engine details.</p>
            </div>
            <dl className={styles.metaList}>
              <div>
                <dt>OSCraft</dt>
                <dd>
                  <Badge tone="neutral" size="sm">
                    Version 0.1.0
                  </Badge>
                </dd>
              </div>
              <div>
                <dt>Storage engine</dt>
                <dd>Zig 0.17</dd>
              </div>
              <div>
                <dt>Running as</dt>
                <dd>Local user</dd>
              </div>
              <div>
                <dt>Interface</dt>
                <dd>
                  <span className={styles.inlineIcon}>
                    <Info size={14} strokeWidth={1.75} />
                    React in a native window
                  </span>
                </dd>
              </div>
            </dl>
          </section>
        </div>
      </div>
    </>
  );
}
