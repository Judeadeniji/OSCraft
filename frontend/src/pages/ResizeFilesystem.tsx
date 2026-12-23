import { useState } from "react";
import { Check } from "lucide-react";
import { Alert } from "@/components/arc/alert/alert";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import {
  Dialog,
  DialogClose,
  DialogContent,
} from "@/components/arc/dialog/dialog";
import { Select } from "@/components/arc/select/select";
import { Slider } from "@/components/arc/slider/slider";
import { PageHeader } from "@/components/PageHeader";
import { filesystems, formatGb, percent } from "@/data/mock";
import type { PageProps } from "@/types/navigation";
import styles from "./ResizeFilesystem.module.css";

export default function ResizeFilesystem(_props: PageProps) {
  const [selectedId, setSelectedId] = useState(filesystems[0].id);
  const selected = filesystems.find((item) => item.id === selectedId) ?? filesystems[0];
  const [size, setSize] = useState(selected.maxSizeGb);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [applied, setApplied] = useState(false);

  const growable = selected.maxSizeGb > selected.sizeGb;
  const added = Math.max(0, size - selected.sizeGb);
  const freeInside = Math.max(0, selected.sizeGb - selected.usedGb);
  const usedShare = size > 0 ? (selected.usedGb / size) * 100 : 0;
  const freeShare = size > 0 ? (freeInside / size) * 100 : 0;
  const addedShare = size > 0 ? (added / size) * 100 : 0;

  const chooseFilesystem = (id: string) => {
    setSelectedId(id);
    const next = filesystems.find((item) => item.id === id);
    if (next) setSize(next.maxSizeGb);
    setApplied(false);
  };

  const confirm = () => {
    setDialogOpen(false);
    setApplied(true);
  };

  return (
    <>
      <PageHeader
        title="Resize filesystem"
        description="Grow an ext4 or XFS filesystem to use the partition space already available."
      />

      {applied ? (
        <div className={styles.alertWrap}>
          <Alert tone="success" title="Filesystem resized">
            {selected.mountpoint} is now {formatGb(size)} and ready to use.
          </Alert>
        </div>
      ) : null}

      <div className={styles.layout}>
        <section className={styles.panel}>
          <div className={styles.selectWrap}>
            <Select
              label="Filesystem"
              value={selectedId}
              onValueChange={chooseFilesystem}
              options={filesystems.map((item) => ({
                value: item.id,
                label: `${item.mountpoint} (${item.fstype})`,
              }))}
            />
          </div>

          <div className={styles.fsHead}>
            <div>
              <h2>{selected.mountpoint}</h2>
              <p className={styles.subtle}>
                {selected.fstype} on {selected.device} · mounted and online
              </p>
            </div>
            <Badge tone={growable ? "info" : "neutral"} size="sm">
              {growable ? "Can grow" : "Full size"}
            </Badge>
          </div>

          <div className={styles.sizeSummary}>
            <div>
              <span className={styles.sizeLabel}>Current size</span>
              <span className={styles.sizeValue}>{formatGb(selected.sizeGb)}</span>
            </div>
            <div>
              <span className={styles.sizeLabel}>New size</span>
              <span className={styles.sizeValueStrong}>{formatGb(size)}</span>
            </div>
            <div>
              <span className={styles.sizeLabel}>Used</span>
              <span className={styles.sizeValue}>{percent(selected.usedGb, selected.sizeGb)}%</span>
            </div>
          </div>

          <div className={styles.barBlock}>
            <div
              className={styles.sizeBar}
              role="img"
              aria-label={`Space map for ${selected.mountpoint}: ${formatGb(selected.usedGb)} used, ${formatGb(freeInside)} free, ${formatGb(added)} to add`}
            >
              <span className={styles.used} style={{ flexGrow: usedShare }} />
              {freeShare > 0 ? (
                <span className={styles.free} style={{ flexGrow: freeShare }} />
              ) : null}
              {addedShare > 0 ? (
                <span className={styles.added} style={{ flexGrow: addedShare }} />
              ) : null}
            </div>
            <div className={styles.legend}>
              <span>
                <i className={`${styles.swatch} ${styles.swatchUsed}`} />
                Used {formatGb(selected.usedGb)}
              </span>
              <span>
                <i className={`${styles.swatch} ${styles.swatchFree}`} />
                Free inside filesystem {formatGb(freeInside)}
              </span>
              {added > 0 ? (
                <span>
                  <i className={`${styles.swatch} ${styles.swatchAdded}`} />
                  New space {formatGb(added)}
                </span>
              ) : null}
            </div>
          </div>

          {growable ? (
            <Slider
              label="New filesystem size"
              min={selected.sizeGb}
              max={selected.maxSizeGb}
              step={10}
              value={size}
              onValueChange={(value) => {
                setSize(typeof value === "number" ? value : value[0]);
                setApplied(false);
              }}
              format={(value) => formatGb(value)}
              marks={[
                { value: selected.sizeGb, label: formatGb(selected.sizeGb) },
                { value: selected.maxSizeGb, label: formatGb(selected.maxSizeGb) },
              ]}
            />
          ) : (
            <Alert tone="info" title="Already using the whole partition">
              {selected.mountpoint} fills all {formatGb(selected.maxSizeGb)} of its partition.
              Expand the partition from the Drives screen before growing this filesystem.
            </Alert>
          )}

          {growable ? (
            <Alert tone="warning" title="Keep the computer on">
              Resizing runs while the filesystem stays mounted. Avoid restarting until it
              finishes, which usually takes a few seconds.
            </Alert>
          ) : null}

          <div className={styles.footer}>
            <span className={styles.footerHint}>
              {growable
                ? `${formatGb(added)} will be added to ${selected.mountpoint}.`
                : "Choose a filesystem with available partition space."}
            </span>
            <Button
              variant="primary"
              disabled={!growable || applied}
              onClick={() => setDialogOpen(true)}
            >
              {applied ? "Resize complete" : "Resize filesystem"}
            </Button>
          </div>
        </section>

        <aside className={styles.sidePanel}>
          <div className={styles.sideHead}>
            <div>
              <h2>{growable ? "Ready to grow" : "Nothing to add"}</h2>
              <p className={styles.panelDesc}>
                {growable
                  ? "The filesystem passed its pre-checks."
                  : "This filesystem already fills its partition."}
              </p>
            </div>
            <Badge tone={growable ? "success" : "neutral"} dot size="sm">
              {growable ? "Checked" : "Complete"}
            </Badge>
          </div>

          <div className={styles.stat}>
            <span className={styles.statValue}>
              {growable ? formatGb(selected.maxSizeGb - selected.sizeGb) : "0 GB"}
            </span>
            <span className={styles.statLabel}>Available to add</span>
          </div>

          <dl className={styles.metaList}>
            <div>
              <dt>Filesystem</dt>
              <dd>{selected.fstype}</dd>
            </div>
            <div>
              <dt>Mounted at</dt>
              <dd className="mono">{selected.mountpoint}</dd>
            </div>
            <div>
              <dt>Device</dt>
              <dd className="mono">{selected.device}</dd>
            </div>
            <div>
              <dt>Online resize</dt>
              <dd className={styles.okValue}>
                {growable ? (
                  <>
                    <Check size={13} strokeWidth={2.2} />
                    Supported
                  </>
                ) : (
                  "Not needed"
                )}
              </dd>
            </div>
          </dl>

          <ul className={styles.checkList}>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={13} strokeWidth={2.2} />
              </span>
              No process is blocking a grow operation
            </li>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={13} strokeWidth={2.2} />
              </span>
              Partition table backup is ready
            </li>
            <li>
              <span className={styles.checkIcon} aria-hidden="true">
                <Check size={13} strokeWidth={2.2} />
              </span>
              Filesystem passed its consistency check
            </li>
          </ul>
        </aside>
      </div>

      <Dialog open={dialogOpen} onOpenChange={setDialogOpen}>
        <DialogContent
          title={`Grow ${selected.mountpoint} to ${formatGb(size)}?`}
          description={`OSCraft will grow the ${selected.fstype} filesystem while it stays mounted at ${selected.mountpoint}. You can keep using the computer.`}
        >
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button variant="primary" onClick={confirm}>
              Resize filesystem
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
