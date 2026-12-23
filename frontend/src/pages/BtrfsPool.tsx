import { useState } from "react";
import { Check, HardDrive, Plus, Scale } from "lucide-react";
import { Alert } from "@/components/arc/alert/alert";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import {
  Dialog,
  DialogClose,
  DialogContent,
} from "@/components/arc/dialog/dialog";
import { Input } from "@/components/arc/input/input";
import { Progress } from "@/components/arc/progress/progress";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { UsageMeter } from "@/components/arc/usage-meter/usage-meter";
import { PageHeader } from "@/components/PageHeader";
import { formatGb, percent, pools } from "@/data/mock";
import type { PageProps } from "@/types/navigation";
import styles from "./BtrfsPool.module.css";

export default function BtrfsPool(_props: PageProps) {
  const [poolId, setPoolId] = useState("system");
  const pool = pools.find((item) => item.id === poolId) ?? pools[0];

  const [addOpen, setAddOpen] = useState(false);
  const [balanceOpen, setBalanceOpen] = useState(false);
  const [removeDevice, setRemoveDevice] = useState<string | null>(null);
  const [devicePath, setDevicePath] = useState("");
  const [notice, setNotice] = useState<{ title: string; body: string } | null>(null);

  const clearNotice = () => {
    setNotice(null);
  };

  return (
    <>
      <PageHeader
        title="Btrfs pool"
        description="See how your Btrfs space is laid out and keep pool devices healthy."
        actions={
          <>
            <Button variant="secondary" size="sm" onClick={() => setAddOpen(true)}>
              <Plus size={14} />
              Add device
            </Button>
            <Button variant="primary" size="sm" onClick={() => setBalanceOpen(true)}>
              <Scale size={14} />
              Balance pool
            </Button>
          </>
        }
      />

      {notice ? (
        <div className={styles.noticeWrap}>
          <Alert tone="success" title={notice.title} onDismiss={clearNotice}>
            {notice.body}
          </Alert>
        </div>
      ) : null}

      <div className={styles.switchRow}>
        <SegmentedControl
          label="Choose pool"
          value={poolId}
          onValueChange={(value) => {
            setPoolId(value);
          }}
          options={pools.map((item) => ({ value: item.id, label: item.name }))}
        />
      </div>

      <div className={styles.layout}>
        <div className={styles.column}>
          <section className={styles.panel} aria-labelledby="pool-title">
            <div className={styles.panelHead}>
              <div>
                <div className={styles.titleRow}>
                  <h2 id="pool-title">{pool.name}</h2>
                  <Badge tone="success" dot size="sm">
                    Healthy
                  </Badge>
                </div>
                <p className={styles.panelDesc}>
                  Mounted at <span className="mono">{pool.mountpoint}</span>
                </p>
              </div>
              <div className={styles.headStat}>
                <span className={styles.headValue}>{formatGb(pool.usableGb)}</span>
                <span className={styles.headLabel}>usable space</span>
              </div>
            </div>
            <div className={styles.meterWrap}>
              <UsageMeter
                label="Space used"
                limit={pool.usableGb}
                unit="GB"
                decimals={0}
                freeLabel="Free space"
                segments={[
                  {
                    id: "files",
                    label: "Files and snapshots",
                    value: pool.usedGb,
                  },
                ]}
              />
            </div>
          </section>

          <section className={styles.panel} aria-labelledby="devices-title">
            <div className={styles.panelHead}>
              <div>
                <h2 id="devices-title" className={styles.panelTitle}>
                  Devices
                </h2>
                <p className={styles.panelDesc}>
                  {pool.devices.length} of {pool.devices.length} devices online
                </p>
              </div>
            </div>
            <ul className={styles.deviceList}>
              {pool.devices.map((device) => (
                <li key={device.id} className={styles.deviceRow}>
                  <span className={styles.deviceIcon} aria-hidden="true">
                    <HardDrive size={17} strokeWidth={1.75} />
                  </span>
                  <div className={styles.deviceMain}>
                    <div className={styles.deviceTitleRow}>
                      <span className={`${styles.deviceName} mono`}>{device.device}</span>
                      <Badge tone="success" dot size="sm">
                        Ready
                      </Badge>
                    </div>
                    <span className={styles.deviceMeta}>
                      {formatGb(device.sizeGb)} total · {formatGb(device.usedGb)} used
                    </span>
                    <div className={styles.deviceProgress}>
                      <Progress
                        label={`${device.device} usage`}
                        value={percent(device.usedGb, device.sizeGb)}
                        showValue
                      />
                    </div>
                  </div>
                  <Button
                    variant="secondary"
                    size="sm"
                    disabled={pool.devices.length <= 1}
                    onClick={() => setRemoveDevice(device.device)}
                  >
                    Remove
                  </Button>
                </li>
              ))}
            </ul>
          </section>
        </div>

        <aside className={styles.column}>
          <section className={styles.panel} aria-labelledby="profiles-title">
            <div className={styles.panelHead}>
              <div>
                <h2 id="profiles-title" className={styles.panelTitle}>
                  Allocation profiles
                </h2>
                <p className={styles.panelDesc}>How each kind of data is stored.</p>
              </div>
            </div>
            <dl className={styles.profileList}>
              <div>
                <dt>Data</dt>
                <dd>
                  <Badge
                    tone={pool.profiles.data === "RAID1" ? "info" : "neutral"}
                    size="sm"
                  >
                    {pool.profiles.data}
                  </Badge>
                </dd>
              </div>
              <div>
                <dt>Metadata</dt>
                <dd>
                  <Badge
                    tone={pool.profiles.metadata === "RAID1" ? "info" : "neutral"}
                    size="sm"
                  >
                    {pool.profiles.metadata}
                  </Badge>
                </dd>
              </div>
              <div>
                <dt>System</dt>
                <dd>
                  <Badge
                    tone={pool.profiles.system === "RAID1" ? "info" : "neutral"}
                    size="sm"
                  >
                    {pool.profiles.system}
                  </Badge>
                </dd>
              </div>
            </dl>
            <dl className={styles.metaList}>
              <div>
                <dt>Usable space</dt>
                <dd>{formatGb(pool.usableGb)}</dd>
              </div>
              <div>
                <dt>Raw capacity</dt>
                <dd>{formatGb(pool.rawSizeGb)}</dd>
              </div>
            </dl>
            {pool.profiles.data === "Single" ? (
              <Alert tone="info" title="Single copies">
                Add a second device and switch to RAID1 to keep two copies of important
                files.
              </Alert>
            ) : null}
          </section>

          <section className={styles.panel} aria-labelledby="health-title">
            <div className={styles.panelHead}>
              <div>
                <h2 id="health-title" className={styles.panelTitle}>
                  Pool health
                </h2>
                <p className={styles.panelDesc}>Last checked 4 minutes ago.</p>
              </div>
            </div>
            <ul className={styles.checkList}>
              <li>
                <span className={styles.checkIcon} aria-hidden="true">
                  <Check size={13} strokeWidth={2.2} />
                </span>
                All devices are online and writable
              </li>
              <li>
                <span className={styles.checkIcon} aria-hidden="true">
                  <Check size={13} strokeWidth={2.2} />
                </span>
                No read or write errors reported
              </li>
              <li>
                <span className={styles.checkIcon} aria-hidden="true">
                  <Check size={13} strokeWidth={2.2} />
                </span>
                Last scrub finished 3 days ago
              </li>
            </ul>
          </section>
        </aside>
      </div>

      <Dialog open={addOpen} onOpenChange={setAddOpen}>
        <DialogContent
          title="Add a device to the pool"
          description={
            pool.devices.length > 1
              ? `The new device joins ${pool.name} and becomes available right away. Existing data stays where it is.`
              : `The new device joins ${pool.name} and becomes available right away.`
          }
        >
          <Input
            label="Device path"
            value={devicePath}
            onChange={(event) => setDevicePath(event.target.value)}
            placeholder="/dev/sdd"
            description="Use a whole drive or an unused partition, such as /dev/sdd or /dev/sdd1."
          />
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="primary"
              disabled={devicePath.trim().length === 0}
              onClick={() => {
                setAddOpen(false);
                setNotice({
                  title: "Device ready to add",
                  body: `OSCraft will verify ${devicePath.trim()} before adding it to ${pool.name}.`,
                });
                setDevicePath("");
              }}
            >
              Add device
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={balanceOpen} onOpenChange={setBalanceOpen}>
        <DialogContent
          title={`Balance ${pool.name}?`}
          description={`Balance redistributes existing data across the ${pool.devices.length} ${
            pool.devices.length === 1 ? "device" : "devices"
          } so each one holds a balanced share. You can pause or cancel it later.`}
        >
          <Alert tone="info" title="Runs in the background">
            You can keep using the computer while the balance runs.
          </Alert>
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="primary"
              onClick={() => {
                setBalanceOpen(false);
                setNotice({
                  title: "Balance ready",
                  body: `${pool.name} will be balanced in the background. You can pause or cancel it at any time.`,
                });
              }}
            >
              Balance pool
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog
        open={removeDevice !== null}
        onOpenChange={(open) => {
          if (!open) setRemoveDevice(null);
        }}
      >
        <DialogContent
          title={`Remove ${removeDevice ?? "this device"}?`}
          description={`Btrfs will move data off ${
            removeDevice ?? "the device"
          } before removing it from ${pool.name}. This needs enough free space on the remaining devices.`}
        >
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="danger"
              onClick={() => {
                const device = removeDevice;
                setRemoveDevice(null);
                setNotice({
                  title: "Device removal prepared",
                  body: `OSCraft will move data off ${device} before removing it from ${pool.name}.`,
                });
              }}
            >
              Remove device
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
