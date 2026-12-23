import { useEffect, useRef, useState } from "react";
import { ArrowRight, Check, HardDrive, RefreshCw } from "lucide-react";
import { Button } from "@/components/arc/button/button";
import { PageHeader } from "@/components/PageHeader";
import { PartitionBar, type PartitionKind, type PartitionSegment } from "@/components/PartitionBar";
import { ThroughputChart } from "@/components/ThroughputChart";
import { drives, formatGb, percent, type Drive } from "@/data/mock";
import type { PageProps } from "@/types/navigation";
import styles from "./Drives.module.css";

type OperationId = "backup" | "smart" | "verify";

function segmentKind(partition: Drive["partitions"][number]): PartitionKind {
  if (partition.status === "unallocated") return "unallocated";
  if (partition.status === "system") return "system";
  if (partition.boot) return "boot";
  return "data";
}

function segmentsFor(drive: Drive): PartitionSegment[] {
  return drive.partitions.map((partition) => ({
    id: partition.id,
    label: partition.name,
    sizeGb: partition.sizeGb,
    kind: segmentKind(partition),
    usedGb: partition.usedGb,
  }));
}

function primaryOperationFor(drive: Drive) {
  if (drive.id === "nvme0n1") {
    return {
      copy: "Add 759 GB to the system pool without rebooting.",
      action: "Expand storage" as const,
      page: "expand" as const,
    };
  }
  if (drive.id === "sda") {
    return {
      copy: "Grow Files into the remaining partition space.",
      action: "Resize filesystem" as const,
      page: "resize" as const,
    };
  }
  return {
    copy: "Manage media pool devices and allocation profiles.",
    action: "Open Btrfs pool" as const,
    page: "btrfs" as const,
  };
}

function firstMountFor(drive: Drive): string {
  const systemMount = drive.partitions.find(
    (partition) => partition.status === "system" && partition.mountpoint,
  );
  const anyMount = drive.partitions.find((partition) => partition.mountpoint);
  return systemMount?.mountpoint ?? anyMount?.mountpoint ?? "filesystem";
}

export default function Drives({ onNavigate }: PageProps) {
  const [selectedId, setSelectedId] = useState(drives[0].id);
  const [scanning, setScanning] = useState(false);
  const [lastScan, setLastScan] = useState("4 min ago");
  const [pendingOp, setPendingOp] = useState<OperationId | null>(null);
  const [opResult, setOpResult] = useState<string | null>(null);
  const opTimer = useRef<number | null>(null);
  const scanTimer = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (opTimer.current !== null) window.clearTimeout(opTimer.current);
      if (scanTimer.current !== null) window.clearTimeout(scanTimer.current);
    };
  }, []);

  const selected = drives.find((drive) => drive.id === selectedId) ?? drives[0];
  const driveIndex = drives.findIndex((drive) => drive.id === selected.id);
  const selectedOperation = primaryOperationFor(selected);
  const firstMount = firstMountFor(selected);

  const usedGb = selected.partitions.reduce(
    (sum, partition) => sum + (partition.usedGb ?? 0),
    0,
  );
  const freeGb = Math.max(0, selected.totalGb - usedGb);
  const usedPercent = percent(usedGb, selected.totalGb);
  const health = selected.health;

  const smartRows: { label: string; value: string }[] = [
    health.spinRpm !== undefined
      ? { label: "Spin speed", value: `${health.spinRpm.toLocaleString("en-US")} rpm` }
      : { label: "Wear level", value: `${health.wearPercent ?? 0}%` },
    { label: "Power-on time", value: `${health.powerOnHours.toLocaleString("en-US")} h` },
    { label: "Power cycles", value: health.powerCycles.toLocaleString("en-US") },
    { label: "Data written", value: `${health.writtenTb.toFixed(1)} TB` },
    { label: "Reallocated sectors", value: health.reallocatedSectors.toLocaleString("en-US") },
    { label: "Uncorrectable errors", value: health.uncorrectableErrors.toLocaleString("en-US") },
  ];

  const selectDrive = (id: string) => {
    if (id === selectedId) return;
    if (opTimer.current !== null) {
      window.clearTimeout(opTimer.current);
      opTimer.current = null;
    }
    setPendingOp(null);
    setOpResult(null);
    setSelectedId(id);
  };

  const scan = () => {
    if (scanning) return;
    setScanning(true);
    if (scanTimer.current !== null) window.clearTimeout(scanTimer.current);
    scanTimer.current = window.setTimeout(() => {
      scanTimer.current = null;
      setScanning(false);
      setLastScan("just now");
    }, 900);
  };

  const runOperation = (id: OperationId, result: string) => {
    if (pendingOp !== null) return;
    setPendingOp(id);
    setOpResult(null);
    if (opTimer.current !== null) window.clearTimeout(opTimer.current);
    opTimer.current = window.setTimeout(() => {
      opTimer.current = null;
      setPendingOp(null);
      setOpResult(result);
    }, 750);
  };

  const operations: {
    id: OperationId;
    label: string;
    detail: string;
    action: string;
    result: string;
  }[] = [
    {
      id: "backup",
      label: "Partition table backup",
      detail: "Save GPT header copy",
      action: "Back up",
      result: `GPT backup saved for ${selected.model}.`,
    },
    {
      id: "smart",
      label: "SMART self-test",
      detail: "Short drive health check",
      action: "Run",
      result: "Short self-test passed. No errors reported.",
    },
    {
      id: "verify",
      label: "Filesystem check",
      detail: `Read-only check on ${firstMount}`,
      action: "Check",
      result: `Read-only check passed for ${firstMount}.`,
    },
  ];

  const totalCapacity = drives.reduce((sum, drive) => sum + drive.totalGb, 0);

  return (
    <>
      <PageHeader
        title="Drives"
        description="Inspect drive health, partitions, and operations."
        actions={
          <Button variant="secondary" size="sm" loading={scanning} onClick={scan}>
            <RefreshCw size={13} />
            Scan drives
          </Button>
        }
      />

      <div className={styles.workspace}>
        <div className={styles.leftColumn}>
          <section className={styles.panel} aria-label="Connected drives">
            <div className={styles.panelHead}>
              <div>
                <h2>Connected drives</h2>
                <p className={styles.panelMeta}>
                  {drives.length} drives · {formatGb(totalCapacity)}
                </p>
              </div>
            </div>

            <div className={styles.driveList}>
              {drives.map((drive) => {
                const active = drive.id === selected.id;
                return (
                  <button
                    key={drive.id}
                    type="button"
                    className={`${styles.driveItem} ${active ? styles.driveItemActive : ""}`}
                    aria-pressed={active}
                    onClick={() => selectDrive(drive.id)}
                  >
                    <HardDrive
                      size={15}
                      strokeWidth={1.75}
                      aria-hidden="true"
                      className={styles.driveIcon}
                    />
                    <span className={styles.driveCopy}>
                      <span className={styles.driveName}>{drive.model}</span>
                      <span className={styles.driveMeta}>
                        {drive.name} · {drive.bus} · {formatGb(drive.totalGb)}
                      </span>
                    </span>
                  </button>
                );
              })}
            </div>

            <p className={styles.listFoot}>Scanned {lastScan}</p>
          </section>

          <section className={styles.panel} aria-labelledby="operations-heading">
            <div className={styles.panelHead}>
              <div>
                <h2 id="operations-heading">Operations</h2>
              </div>
            </div>

            <div className={styles.primaryOperation}>
              <p>{selectedOperation.copy}</p>
              <Button
                variant="primary"
                size="sm"
                className={styles.fullButton}
                onClick={() => onNavigate(selectedOperation.page)}
              >
                {selectedOperation.action}
                <ArrowRight size={14} />
              </Button>
            </div>

            <ul className={styles.operationList} aria-label="Drive operations">
              {operations.map((operation) => (
                <li key={operation.id} className={styles.operationRow}>
                  <div className={styles.operationCopy}>
                    <p>{operation.label}</p>
                    <span>{operation.detail}</span>
                  </div>
                  <Button
                    variant="secondary"
                    size="sm"
                    loading={pendingOp === operation.id}
                    disabled={pendingOp !== null && pendingOp !== operation.id}
                    onClick={() => runOperation(operation.id, operation.result)}
                  >
                    {operation.action}
                  </Button>
                </li>
              ))}
            </ul>

            {opResult ? (
              <p className={styles.operationResult} role="status">
                <Check size={13} strokeWidth={2} aria-hidden="true" />
                {opResult}
              </p>
            ) : null}
          </section>
        </div>

        <div className={styles.rightColumn}>
          <section className={styles.panel} aria-labelledby="drive-title">
            <div className={styles.detailHead}>
              <div className={styles.detailIdentity}>
                <h2 id="drive-title">{selected.model}</h2>
                <p className={styles.detailMeta}>
                  {selected.name} · {selected.bus} ·{" "}
                  <span className="mono">{selected.device}</span>
                </p>
              </div>
              <span className={styles.health}>
                <span className={styles.healthDot} aria-hidden="true" />
                Healthy
              </span>
            </div>

            <dl className={styles.stats}>
              <div className={styles.stat}>
                <dt>Capacity</dt>
                <dd>{formatGb(selected.totalGb)}</dd>
              </div>
              <div className={styles.stat}>
                <dt>Used</dt>
                <dd>
                  {formatGb(usedGb)}
                  <span className={styles.statAside}>{usedPercent}%</span>
                </dd>
              </div>
              <div className={styles.stat}>
                <dt>Free</dt>
                <dd>{formatGb(freeGb)}</dd>
              </div>
              <div className={styles.stat}>
                <dt>Temperature</dt>
                <dd>{health.temperatureC} °C</dd>
              </div>
            </dl>

            <PartitionBar
              segments={segmentsFor(selected)}
              caption={`${selected.model} partitions`}
              legend={false}
            />

            <div className={styles.sectionHead}>
              <h3>Partitions</h3>
              <span>GPT · 512-byte sectors</span>
            </div>

            <div className={styles.partitionTable}>
              <div className={`${styles.partitionColumns} ${styles.tableHead}`} aria-hidden="true">
                <span className={styles.colIndex}>#</span>
                <span>Partition</span>
                <span>Filesystem</span>
                <span>Used</span>
                <span className={styles.colSize}>Size</span>
              </div>
              <ul className={styles.partitionList} aria-label="Partitions">
                {selected.partitions.map((partition) => {
                  const isGap = partition.status === "unallocated";
                  const partitionPercent =
                    partition.usedGb !== undefined
                      ? percent(partition.usedGb, partition.sizeGb)
                      : 0;
                  return (
                    <li
                      key={partition.id}
                      className={`${styles.partitionRow} ${styles.partitionColumns} ${
                        isGap ? styles.partitionGap : ""
                      }`}
                    >
                      <span className={`${styles.colIndex} ${styles.partIndex}`}>
                        {partition.number ?? "–"}
                      </span>
                      <span className={styles.partName}>
                        <span className={styles.partTitle}>{partition.name}</span>
                        <span className={styles.partRole}>
                          {isGap ? "Available for a new partition" : partition.role}
                        </span>
                      </span>
                      <span className={styles.partFs}>
                        {isGap ? (
                          <span className={styles.freeState}>—</span>
                        ) : (
                          <>
                            <span className={styles.partFsType}>{partition.fstype}</span>
                            {partition.mountpoint ? (
                              <span className={`${styles.partMount} mono`}>
                                {partition.mountpoint}
                              </span>
                            ) : null}
                          </>
                        )}
                      </span>
                      {partition.usedGb !== undefined ? (
                        <span
                          className={styles.partUsage}
                          title={`${formatGb(partition.usedGb)} used`}
                        >
                          <span className={styles.usageTrack} aria-hidden="true">
                            <span
                              className={styles.usageFill}
                              style={{ width: `${partitionPercent}%` }}
                            />
                          </span>
                          <span className={styles.usageValue}>{partitionPercent}%</span>
                        </span>
                      ) : (
                        <span className={styles.partFree}>—</span>
                      )}
                      <span className={`${styles.partSize} ${styles.colSize}`}>
                        {formatGb(partition.sizeGb)}
                      </span>
                    </li>
                  );
                })}
              </ul>
            </div>

            <dl className={styles.hardware}>
              <div>
                <dt>Serial number</dt>
                <dd className="mono">{selected.serial}</dd>
              </div>
              <div>
                <dt>Firmware</dt>
                <dd className="mono">{selected.firmware}</dd>
              </div>
              <div>
                <dt>Interface</dt>
                <dd>{selected.link}</dd>
              </div>
              <div>
                <dt>Form factor</dt>
                <dd>{selected.formFactor}</dd>
              </div>
            </dl>
          </section>

          <div className={styles.analysisGrid}>
            <section className={`${styles.panel} ${styles.chartPanel}`} aria-labelledby="activity-heading">
              <div className={styles.panelHead}>
                <div>
                  <h2 id="activity-heading">Drive activity</h2>
                </div>
                <span className={styles.liveState}>
                  <span className={styles.liveDot} aria-hidden="true" />
                  Live
                </span>
              </div>
              <ThroughputChart key={selected.id} seed={driveIndex} />
            </section>

            <section className={styles.panel} aria-labelledby="smart-heading">
              <div className={styles.panelHead}>
                <div>
                  <h2 id="smart-heading">SMART attributes</h2>
                  <p className={styles.panelMeta}>Self-assessment passed</p>
                </div>
              </div>
              <dl className={styles.smartList}>
                {smartRows.map((row) => (
                  <div key={row.label} className={styles.smartRow}>
                    <dt>{row.label}</dt>
                    <dd>{row.value}</dd>
                  </div>
                ))}
              </dl>
            </section>
          </div>
        </div>
      </div>
    </>
  );
}
