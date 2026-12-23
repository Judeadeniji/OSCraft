import { useState } from "react";
import { ArrowRight, Check, RefreshCw } from "lucide-react";
import { Button } from "@/components/arc/button/button";
import { PageHeader } from "@/components/PageHeader";
import { PartitionBar, type PartitionKind, type PartitionSegment } from "@/components/PartitionBar";
import { ThroughputChart } from "@/components/ThroughputChart";
import { drives, formatGb, percent } from "@/data/mock";
import type { PageProps } from "@/types/navigation";
import styles from "./Overview.module.css";

const systemDrive = drives[0];

const totalCapacityGb = drives.reduce((sum, drive) => sum + drive.totalGb, 0);
const usedCapacityGb = drives.reduce(
  (sum, drive) =>
    sum +
    drive.partitions.reduce((used, partition) => used + (partition.usedGb ?? 0), 0),
  0,
);
const storagePercent = Math.round((usedCapacityGb / totalCapacityGb) * 100);

function segmentKind(partition: (typeof drives)[number]["partitions"][number]): PartitionKind {
  if (partition.status === "unallocated") return "unallocated";
  if (partition.status === "system") return "system";
  if (partition.boot) return "boot";
  return "data";
}

const systemSegments: PartitionSegment[] = systemDrive.partitions.map((partition) => ({
  id: partition.id,
  label: partition.name,
  sizeGb: partition.sizeGb,
  kind: segmentKind(partition),
  usedGb: partition.usedGb,
}));

export default function Overview({ onNavigate }: PageProps) {
  const [scanning, setScanning] = useState(false);

  const scan = () => {
    setScanning(true);
    window.setTimeout(() => setScanning(false), 900);
  };

  return (
    <>
      <PageHeader
        title="Overview"
        description="Linux 6.12 · Last scanned 4 min ago"
        actions={
          <Button variant="secondary" size="sm" loading={scanning} onClick={scan}>
            <RefreshCw size={13} />
            Scan drives
          </Button>
        }
      />

      <section className={styles.summaryStrip} aria-label="Storage summary">
        <div className={styles.summaryCell}>
          <span className={styles.summaryLabel}>Total capacity</span>
          <span className={styles.summaryValue}>{formatGb(totalCapacityGb)}</span>
        </div>
        <div className={styles.summaryCell}>
          <span className={styles.summaryLabel}>Used space</span>
          <span className={styles.summaryValue}>
            {formatGb(usedCapacityGb)}
            <span className={styles.summaryAside}>{storagePercent}%</span>
          </span>
        </div>
        <div className={styles.summaryCell}>
          <span className={styles.summaryLabel}>Unallocated</span>
          <span className={styles.summaryValue}>759 GB</span>
        </div>
        <div className={styles.summaryCell}>
          <span className={styles.summaryLabel}>Btrfs pools</span>
          <span className={styles.summaryValue}>2</span>
        </div>
      </section>

      <div className={styles.primaryGrid}>
        <section className={`${styles.panel} ${styles.systemPanel}`} aria-labelledby="system-drive-heading">
          <div className={styles.panelHead}>
            <div>
              <h2 id="system-drive-heading">System drive</h2>
              <p className={styles.panelMeta}>Samsung SSD 990 PRO · 1 TB NVMe</p>
            </div>
            <span className={styles.mountState}>
              <span className={styles.mountDot} aria-hidden="true" />
              Mounted at /
            </span>
          </div>

          <div className={styles.systemMap}>
            <PartitionBar
              segments={systemSegments}
              caption="System drive partitions"
              legend={false}
            />
          </div>

          <dl className={styles.facts}>
            <div>
              <dt>Partition table</dt>
              <dd>GPT</dd>
            </div>
            <div>
              <dt>System filesystem</dt>
              <dd>Btrfs · 86 GB used</dd>
            </div>
            <div>
              <dt>Boot partition</dt>
              <dd>FAT32 · /boot/efi</dd>
            </div>
          </dl>

          <div className={styles.systemFoot}>
            <p className={styles.footCopy}>
              Add this space to the Btrfs system pool without rebooting.
            </p>
            <Button variant="primary" size="sm" onClick={() => onNavigate("expand")}>
              Expand storage
              <ArrowRight size={14} />
            </Button>
          </div>
        </section>

        <section className={`${styles.panel} ${styles.chartPanel}`} aria-labelledby="activity-heading">
          <div className={styles.panelHead}>
            <div>
              <h2 id="activity-heading">Disk activity</h2>
            </div>
            <span className={styles.liveState}>
              <span className={styles.liveDot} aria-hidden="true" />
              Live
            </span>
          </div>
          <ThroughputChart />
        </section>
      </div>

      <div className={styles.secondaryGrid}>
        <section className={styles.panel} aria-labelledby="drives-heading">
          <div className={styles.panelHead}>
            <div>
              <h2 id="drives-heading">Drives</h2>
              <p className={styles.panelMeta}>All healthy</p>
            </div>
            <Button variant="ghost" size="sm" onClick={() => onNavigate("drives")}>
              Manage
              <ArrowRight size={13} />
            </Button>
          </div>

          <div className={styles.driveTable}>
            <div className={`${styles.driveColumns} ${styles.tableHead}`} aria-hidden="true">
              <span>Drive</span>
              <span className={styles.colRight}>Capacity</span>
              <span>Used</span>
            </div>
            <ul className={styles.driveList}>
              {drives.map((drive) => {
                const usedGb = drive.partitions.reduce(
                  (sum, partition) => sum + (partition.usedGb ?? 0),
                  0,
                );
                const usedPercent = percent(usedGb, drive.totalGb);
                return (
                  <li key={drive.id}>
                    <button
                      type="button"
                      className={`${styles.driveRow} ${styles.driveColumns}`}
                      onClick={() => onNavigate("drives")}
                    >
                      <span className={styles.driveText}>
                        <span className={styles.driveName}>{drive.model}</span>
                        <span className={styles.driveMeta}>
                          {drive.name} · {drive.bus}
                        </span>
                      </span>
                      <span className={`${styles.cellCapacity} ${styles.colRight}`}>
                        {formatGb(drive.totalGb)}
                      </span>
                      <span className={styles.usageCell}>
                        <span className={styles.usageTrack} aria-hidden="true">
                          <span
                            className={styles.usageFill}
                            style={{ width: `${usedPercent}%` }}
                          />
                        </span>
                        <span className={styles.usageValue}>{usedPercent}%</span>
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
          </div>
        </section>

        <section className={styles.panel} aria-labelledby="safety-heading">
          <div className={styles.panelHead}>
            <div>
              <h2 id="safety-heading">Safety check</h2>
              <p className={styles.panelMeta}>All checks passed</p>
            </div>
          </div>

          <ul className={styles.checkList}>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={14} strokeWidth={2} />
              </span>
              <p>Partition table backed up</p>
            </li>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={14} strokeWidth={2} />
              </span>
              <p>Boot partition healthy</p>
            </li>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={14} strokeWidth={2} />
              </span>
              <p>System filesystem ready</p>
            </li>
          </ul>

          <div className={styles.safetyFoot}>
            <Button variant="ghost" size="sm" onClick={() => onNavigate("boot")}>
              Boot &amp; recovery
              <ArrowRight size={13} />
            </Button>
          </div>
        </section>
      </div>
    </>
  );
}
