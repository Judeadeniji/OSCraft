import { useState } from "react";
import { ArrowRight, Check, RotateCcw } from "lucide-react";
import { Accordion } from "@/components/arc/accordion/accordion";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import {
  Dialog,
  DialogClose,
  DialogContent,
} from "@/components/arc/dialog/dialog";
import { RadioGroup } from "@/components/arc/radio-group/radio-group";
import { Stepper } from "@/components/arc/stepper/stepper";
import { Switch } from "@/components/arc/switch/switch";
import { PageHeader } from "@/components/PageHeader";
import { PartitionBar, type PartitionSegment } from "@/components/PartitionBar";
import type { PageProps } from "@/types/navigation";
import styles from "./ExpandStorage.module.css";

const steps = [
  { id: "drive", label: "Choose drive", description: "Pick where to add space" },
  { id: "space", label: "Check space", description: "Confirm the unallocated gap" },
  { id: "review", label: "Review plan", description: "See what will change" },
  { id: "apply", label: "Apply", description: "Confirm and run" },
];

const beforeSegments: PartitionSegment[] = [
  { id: "boot", label: "Boot files", sizeGb: 1, kind: "boot" },
  { id: "system", label: "Linux system", sizeGb: 240, kind: "system" },
  { id: "free", label: "Unallocated", sizeGb: 759, kind: "unallocated" },
];

const afterSegments: PartitionSegment[] = [
  { id: "boot", label: "Boot files", sizeGb: 1, kind: "boot" },
  { id: "system", label: "Linux system", sizeGb: 240, kind: "system" },
  { id: "new", label: "New pool space", sizeGb: 759, kind: "new" },
];

const reviewPoints = [
  "A new 759 GB partition is created on Samsung SSD 990 PRO.",
  "The new partition is added to your Btrfs pool mounted at /.",
  "Existing files, boot entries, and partitions stay in place.",
  "No reboot is needed. The system keeps running throughout.",
];

const technicalDetails = (
  <pre className={styles.code}>
    {`sgdisk -n=3:0:0 -t=3:8300 /dev/nvme0n1
partprobe /dev/nvme0n1
btrfs device add -f /dev/nvme0n1p3 /`}
  </pre>
);

export default function ExpandStorage({ onNavigate }: PageProps) {
  const [step, setStep] = useState(0);
  const [driveId, setDriveId] = useState("nvme0n1");
  const [previewOnly, setPreviewOnly] = useState(true);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [appliedPreview, setAppliedPreview] = useState(true);

  const canContinue = driveId === "nvme0n1";

  const apply = () => {
    setAppliedPreview(previewOnly);
    setDialogOpen(false);
    setStep(4);
  };

  const reset = () => {
    setStep(0);
    setDriveId("nvme0n1");
    setPreviewOnly(true);
  };

  return (
    <>
      <PageHeader
        title="Expand storage"
        description="Add unused space to your Btrfs system pool while the computer keeps running."
      />

      <div className={styles.stepperPanel}>
        <Stepper
          current={step}
          steps={steps}
          label="Expansion progress"
          completeLabel="Expansion complete"
          onStepSelect={
            step < 4
              ? (index) => {
                  if (index < step) setStep(index);
                }
              : undefined
          }
        />
      </div>

      <section className={styles.panel}>
        {step === 0 ? (
          <>
            <div className={styles.stepBody}>
              <div>
                <h2>Choose a drive to expand</h2>
                <p className={styles.lead}>
                  Only drives with unallocated space can add room to your system pool.
                </p>
              </div>
              <RadioGroup
                label="Available drives"
                value={driveId}
                onValueChange={setDriveId}
                options={[
                  {
                    value: "nvme0n1",
                    label: "Samsung SSD 990 PRO",
                    description: "System drive · 1 TB NVMe · 759 GB unallocated",
                  },
                  {
                    value: "sda",
                    label: "Crucial MX500 2 TB",
                    description: "Data drive · 2 TB SATA · No unallocated space",
                  },
                ]}
              />
              {!canContinue ? (
                <Alert tone="warning" title="No unallocated space on this drive">
                  Choose the system drive to continue, or free space on this drive from the
                  Drives screen first.
                </Alert>
              ) : null}
            </div>
            <div className={styles.footer}>
              <span />
              <Button variant="primary" disabled={!canContinue} onClick={() => setStep(1)}>
                Continue
                <ArrowRight size={15} />
              </Button>
            </div>
          </>
        ) : null}

        {step === 1 ? (
          <>
            <div className={styles.stepBody}>
              <div>
                <h2>Space found on Samsung SSD 990 PRO</h2>
                <p className={styles.lead}>
                  The largest unallocated gap is 759 GB and starts on a clean 1 MiB boundary.
                </p>
              </div>
              <PartitionBar segments={beforeSegments} caption="Current system drive layout" />
              <dl className={styles.factList}>
                <div>
                  <dt>Available space</dt>
                  <dd>759 GB</dd>
                </div>
                <div>
                  <dt>New partition</dt>
                  <dd>Partition 3 on /dev/nvme0n1</dd>
                </div>
                <div>
                  <dt>Target pool</dt>
                  <dd>System pool mounted at /</dd>
                </div>
                <div>
                  <dt>Filesystem</dt>
                  <dd>Btrfs, expanded live</dd>
                </div>
              </dl>
              <Alert tone="info" title="Preview only">
                Nothing has changed yet. OSCraft shows the full plan before you confirm.
              </Alert>
            </div>
            <div className={styles.footer}>
              <Button variant="secondary" onClick={() => setStep(0)}>
                Back
              </Button>
              <Button variant="primary" onClick={() => setStep(2)}>
                Review plan
                <ArrowRight size={15} />
              </Button>
            </div>
          </>
        ) : null}

        {step === 2 ? (
          <>
            <div className={styles.stepBody}>
              <div>
                <h2>Review the expansion</h2>
                <p className={styles.lead}>
                  Check what will change, then apply when you are ready.
                </p>
              </div>

              <ul className={styles.changeList}>
                {reviewPoints.map((point) => (
                  <li key={point}>
                    <span className={styles.checkIcon} aria-hidden="true">
                      <Check size={13} strokeWidth={2.2} />
                    </span>
                    <span>{point}</span>
                  </li>
                ))}
              </ul>

              <div className={styles.compareGrid}>
                <div className={styles.compareBlock}>
                  <p className={styles.compareLabel}>Before</p>
                  <PartitionBar
                    segments={beforeSegments}
                    caption="System drive before expansion"
                    compact
                  />
                </div>
                <div className={styles.compareBlock}>
                  <p className={styles.compareLabel}>After</p>
                  <PartitionBar
                    segments={afterSegments}
                    caption="System drive after expansion"
                    compact
                  />
                </div>
              </div>

              <div className={styles.toggleRow}>
                <div>
                  <p>Preview only</p>
                  <span>Check every step without writing anything to the drive.</span>
                </div>
                <Switch
                  aria-label="Preview only"
                  checked={previewOnly}
                  onCheckedChange={setPreviewOnly}
                />
              </div>

              <Accordion
                defaultOpen={-1}
                items={[{ title: "Technical details", content: technicalDetails }]}
              />
            </div>
            <div className={styles.footer}>
              <Button variant="secondary" onClick={() => setStep(1)}>
                Back
              </Button>
              <Button variant="primary" onClick={() => setDialogOpen(true)}>
                {previewOnly ? "Run preview" : "Apply changes"}
              </Button>
            </div>
          </>
        ) : null}

        {step === 4 ? (
          <>
            <div className={styles.stepBody}>
              <Alert
                tone="success"
                title={appliedPreview ? "Preview completed" : "Storage expanded"}
              >
                {appliedPreview
                  ? "All steps checked successfully. The drive was not changed because preview only is on."
                  : "Your system pool now includes the new 759 GB partition. Total usable space is 999 GB."}
              </Alert>
              <div>
                <h2>{appliedPreview ? "Planned layout" : "New layout"}</h2>
                <p className={styles.lead}>
                  The new partition joins the same Btrfs pool as your Linux system.
                </p>
              </div>
              <PartitionBar segments={afterSegments} caption="System drive after expansion" />
            </div>
            <div className={styles.footer}>
              <Button variant="secondary" onClick={reset}>
                <RotateCcw size={14} />
                Start over
              </Button>
              <Button variant="primary" onClick={() => onNavigate("btrfs")}>
                View Btrfs pool
                <ArrowRight size={15} />
              </Button>
            </div>
          </>
        ) : null}
      </section>

      <Dialog open={dialogOpen} onOpenChange={setDialogOpen}>
        <DialogContent
          title={previewOnly ? "Run a preview?" : "Expand the system drive?"}
          description={
            previewOnly
              ? "OSCraft will check every step without creating a partition or changing the pool."
              : "OSCraft will create a new partition and add it to the Btrfs pool at /. You can keep using the computer while this runs."
          }
        >
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button variant="primary" onClick={apply}>
              {previewOnly ? "Run preview" : "Apply changes"}
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
