import { useState } from "react";
import {
  Check,
  FolderOpen,
  RefreshCw,
  ShieldCheck,
} from "lucide-react";
import { Accordion } from "@/components/arc/accordion/accordion";
import { Alert } from "@/components/arc/alert/alert";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import {
  Dialog,
  DialogClose,
  DialogContent,
} from "@/components/arc/dialog/dialog";
import { RadioGroup } from "@/components/arc/radio-group/radio-group";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/arc/tabs/tabs";
import { PageHeader } from "@/components/PageHeader";
import { espFolders, isoImages, uefiEntries, type UefiEntry } from "@/data/mock";
import type { PageProps } from "@/types/navigation";
import styles from "./BootRecovery.module.css";

const bootloaders = [
  { name: "systemd-boot", detail: "Active bootloader on this computer", state: "Active", tone: "success" as const },
  { name: "GRUB", detail: "Files missing from the EFI System Partition", state: "Incomplete", tone: "warning" as const },
  { name: "Limine", detail: "Not installed", state: "Not installed", tone: "neutral" as const },
  { name: "rEFInd", detail: "Not installed", state: "Not installed", tone: "neutral" as const },
];

const uefiTone: Record<UefiEntry["state"], "success" | "warning" | "neutral"> = {
  current: "success",
  ready: "neutral",
  orphaned: "warning",
  external: "neutral",
};

const uefiLabel: Record<UefiEntry["state"], string> = {
  current: "Current",
  ready: "Ready",
  orphaned: "Missing files",
  external: "External",
};

export default function BootRecovery(_props: PageProps) {
  const [tab, setTab] = useState("uefi");

  const [entries, setEntries] = useState(uefiEntries);
  const [entryToRemove, setEntryToRemove] = useState<UefiEntry | null>(null);

  const [folders, setFolders] = useState(espFolders);
  const [cleanupOpen, setCleanupOpen] = useState(false);
  const [cleanupDone, setCleanupDone] = useState(false);

  const [regenOpen, setRegenOpen] = useState(false);
  const [regenDone, setRegenDone] = useState(false);

  const [isoId, setIsIsoId] = useState(isoImages[0].id);
  const [stageOpen, setStageOpen] = useState(false);
  const [stageDone, setStageDone] = useState(false);

  const orphanedEntries = entries.filter((entry) => entry.state === "orphaned");
  const orphanedFolders = folders.filter((folder) => folder.state === "orphaned");
  const selectedIso = isoImages.find((iso) => iso.id === isoId) ?? isoImages[0];

  const loopbackEntry = `menuentry "${selectedIso.name}" {
  set isofile="${selectedIso.path}"
  loopback loop (hd0,gpt2)$isofile
  linux (loop)${selectedIso.kernel} iso-scan/filename=$isofile
  initrd (loop)${selectedIso.initrd}
}`;

  return (
    <>
      <PageHeader
        title="Boot & recovery"
        description="Keep boot entries tidy and prepare recovery options without using a USB drive."
        actions={
          <Button variant="secondary" size="sm">
            <RefreshCw size={14} />
            Run boot check
          </Button>
        }
      />

      <Tabs value={tab} onValueChange={setTab}>
        <TabsList aria-label="Boot and recovery sections">
          <TabsTrigger value="uefi">UEFI entries</TabsTrigger>
          <TabsTrigger value="esp">ESP cleanup</TabsTrigger>
          <TabsTrigger value="bootloader">Bootloader</TabsTrigger>
          <TabsTrigger value="iso">ISO boot</TabsTrigger>
        </TabsList>

        <TabsContent value="uefi">
          <section className={styles.panel}>
            <div className={styles.tabHead}>
              <div>
                <h2>UEFI boot entries</h2>
                <p className={styles.panelDesc}>
                  Entries stored in NVRAM and the files they point to.
                </p>
              </div>
            </div>

            {orphanedEntries.length > 0 ? (
              <Alert
                tone="warning"
                title={`${orphanedEntries.length} boot ${
                  orphanedEntries.length === 1 ? "entry points" : "entries point"
                } to missing files`}
              >
                {orphanedEntries.map((entry) => entry.label).join(" and ")}{" "}
                {orphanedEntries.length === 1 ? "remains" : "remain"} in NVRAM after their
                files were removed. Removing an entry only clears the boot menu item.
              </Alert>
            ) : (
              <Alert tone="success" title="Boot entries are tidy">
                Every entry in NVRAM points to files that exist.
              </Alert>
            )}

            <div className={styles.entryTable} role="table" aria-label="UEFI entries">
              <div className={`${styles.entryHead} ${styles.entryGrid}`} role="row">
                <span role="columnheader">Order</span>
                <span role="columnheader">Entry</span>
                <span role="columnheader">Partition</span>
                <span role="columnheader">Status</span>
                <span role="columnheader" aria-hidden="true" />
              </div>
              <div role="rowgroup">
                {entries.map((entry) => (
                  <div key={entry.id} className={`${styles.entryRow} ${styles.entryGrid}`} role="row">
                    <span className={`${styles.entryOrder} mono`} role="cell">
                      {entry.order}
                    </span>
                    <div className={styles.entryCopy} role="cell">
                      <p>{entry.label}</p>
                      <span className="mono">{entry.path}</span>
                    </div>
                    <span className={`${styles.entryPartition} mono`} role="cell">
                      {entry.partition}
                    </span>
                    <span role="cell">
                      <Badge tone={uefiTone[entry.state]} dot size="sm">
                        {uefiLabel[entry.state]}
                      </Badge>
                    </span>
                    <span className={styles.entryAction} role="cell">
                      {entry.state === "orphaned" ? (
                        <Button
                          variant="ghost"
                          size="sm"
                          onClick={() => setEntryToRemove(entry)}
                        >
                          Remove
                        </Button>
                      ) : null}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          </section>
        </TabsContent>

        <TabsContent value="esp">
          <section className={styles.panel}>
            <div className={styles.tabHead}>
              <div>
                <h2>ESP cleanup</h2>
                <p className={styles.panelDesc}>
                  Folders stored on the EFI System Partition at{" "}
                  <span className="mono">/boot/efi</span>.
                </p>
              </div>
              <Button
                variant="primary"
                size="sm"
                disabled={orphanedFolders.length === 0}
                onClick={() => setCleanupOpen(true)}
              >
                Remove orphaned folders
              </Button>
            </div>

            {cleanupDone && orphanedFolders.length === 0 ? (
              <Alert tone="success" title="Cleanup complete">
                Orphaned folders were removed and 30.5 MB was freed on the EFI System
                Partition.
              </Alert>
            ) : null}

            {orphanedFolders.length === 0 && !cleanupDone ? (
              <Alert tone="success" title="No orphaned folders">
                The EFI System Partition only contains files used by active bootloaders.
              </Alert>
            ) : null}

            <ul className={styles.folderList}>
              {folders.map((folder) => (
                <li key={folder.path} className={styles.folderRow}>
                  <span className={styles.folderIcon} aria-hidden="true">
                    <FolderOpen size={17} strokeWidth={1.75} />
                  </span>
                  <div className={styles.folderCopy}>
                    <p className="mono">{folder.path}</p>
                    <span>{folder.modified}</span>
                  </div>
                  <span className={styles.folderSize}>{folder.sizeMb.toFixed(1)} MB</span>
                  <Badge
                    tone={
                      folder.state === "orphaned"
                        ? "warning"
                        : folder.state === "active"
                          ? "success"
                          : "neutral"
                    }
                    size="sm"
                  >
                    {folder.state === "orphaned"
                      ? "Orphaned"
                      : folder.state === "active"
                        ? "In use"
                        : "System"}
                  </Badge>
                </li>
              ))}
            </ul>
          </section>
        </TabsContent>

        <TabsContent value="bootloader">
          <section className={styles.panel}>
            <div className={styles.tabHead}>
              <div>
                <h2>Bootloader</h2>
                <p className={styles.panelDesc}>
                  Regenerate the boot menu for the bootloader installed on your EFI System
                  Partition.
                </p>
              </div>
              <Button variant="primary" size="sm" onClick={() => setRegenOpen(true)}>
                Regenerate bootloader
              </Button>
            </div>

            {regenDone ? (
              <Alert tone="success" title="Bootloader regenerated">
                The boot menu now lists 3 installed kernels. Your current boot entry stays
                active.
              </Alert>
            ) : null}

            <div className={styles.bootCard}>
              <span className={styles.bootIcon} aria-hidden="true">
                <ShieldCheck size={22} strokeWidth={1.7} />
              </span>
              <div className={styles.bootCopy}>
                <div className={styles.bootTitleRow}>
                  <h3>systemd-boot</h3>
                  <Badge tone="success" dot size="sm">
                    Detected
                  </Badge>
                </div>
                <p>
                  The current boot menu is generated by systemd-boot. Regenerating updates
                  the kernel list without changing the active entry.
                </p>
                <span className={`${styles.bootPath} mono`}>
                  /boot/efi/loader/loader.conf
                </span>
              </div>
            </div>

            <ul className={styles.detectList}>
              {bootloaders.map((loader) => (
                <li key={loader.name}>
                  <div>
                    <p>{loader.name}</p>
                    <span>{loader.detail}</span>
                  </div>
                  <Badge tone={loader.tone} size="sm">
                    {loader.state}
                  </Badge>
                </li>
              ))}
            </ul>
          </section>
        </TabsContent>

        <TabsContent value="iso">
          <section className={styles.panel}>
            <div className={styles.tabHead}>
              <div>
                <h2>ISO boot</h2>
                <p className={styles.panelDesc}>
                  Boot an ISO image directly with kexec, without writing a USB drive.
                </p>
              </div>
            </div>

            {stageDone ? (
              <Alert tone="success" title="ISO staged">
                {selectedIso.name} is ready for kexec. No reboot has happened.
              </Alert>
            ) : null}

            <RadioGroup
              label="ISO images on this computer"
              value={isoId}
              onValueChange={(value) => {
                setIsIsoId(value);
                setStageDone(false);
              }}
              options={isoImages.map((iso) => ({
                value: iso.id,
                label: iso.name,
                description: `${iso.sizeGb} GB · ${iso.flavor} · ${iso.path}`,
              }))}
            />

            <div className={styles.isoCard}>
              <div className={styles.isoHead}>
                <div>
                  <h3>{selectedIso.name}</h3>
                  <p className={styles.panelDesc}>
                    Detected {selectedIso.flavor} image · {selectedIso.sizeGb} GB
                  </p>
                </div>
                <Badge tone="info" size="sm">
                  {selectedIso.flavor}
                </Badge>
              </div>
              <dl className={styles.metaList}>
                <div>
                  <dt>Kernel</dt>
                  <dd className="mono">{selectedIso.kernel}</dd>
                </div>
                <div>
                  <dt>Initrd</dt>
                  <dd className="mono">{selectedIso.initrd}</dd>
                </div>
                <div>
                  <dt>Boot method</dt>
                  <dd>kexec, zero reboot</dd>
                </div>
              </dl>
              <Alert tone="info" title="Nothing is loaded yet">
                The kernel and initrd are extracted only after you confirm.
              </Alert>
              <Accordion
                defaultOpen={-1}
                items={[
                  {
                    title: "GRUB loopback entry",
                    content: <pre className={styles.code}>{loopbackEntry}</pre>,
                  },
                ]}
              />
            </div>

            <div className={styles.tabFoot}>
              <span className={styles.footHint}>
                Staging prepares the image for the next kexec jump. Your current session stays
                untouched.
              </span>
              <Button variant="primary" onClick={() => setStageOpen(true)}>
                Stage ISO for instant boot
              </Button>
            </div>
          </section>
        </TabsContent>
      </Tabs>

      <Dialog
        open={entryToRemove !== null}
        onOpenChange={(open) => {
          if (!open) setEntryToRemove(null);
        }}
      >
        <DialogContent
          title={`Remove ${entryToRemove?.label ?? "boot"} entry?`}
          description={`OSCraft will remove boot entry ${
            entryToRemove?.order ?? ""
          } from NVRAM. Its files are already missing, so nothing else changes.`}
        >
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="danger"
              onClick={() => {
                if (!entryToRemove) return;
                setEntries((current) =>
                  current.filter((entry) => entry.id !== entryToRemove.id),
                );
                setEntryToRemove(null);
              }}
            >
              Remove entry
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={cleanupOpen} onOpenChange={setCleanupOpen}>
        <DialogContent
          title={`Remove ${orphanedFolders.length} orphaned ${
            orphanedFolders.length === 1 ? "folder" : "folders"
          }?`}
          description={`This deletes ${orphanedFolders
            .map((folder) => folder.path)
            .join(" and ")} and frees 30.5 MB. No active boot entry uses them.`}
        >
          <Alert tone="warning" title="This cannot be undone">
            The files in these folders will be permanently deleted from the EFI System
            Partition.
          </Alert>
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="danger"
              onClick={() => {
                setFolders((current) =>
                  current.filter((folder) => folder.state !== "orphaned"),
                );
                setCleanupOpen(false);
                setCleanupDone(true);
              }}
            >
              Remove folders
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={regenOpen} onOpenChange={setRegenOpen}>
        <DialogContent
          title="Regenerate systemd-boot?"
          description="OSCraft will rebuild the boot menu from the kernels installed on this computer. Your current boot entry stays active."
        >
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="primary"
              onClick={() => {
                setRegenOpen(false);
                setRegenDone(true);
              }}
            >
              Regenerate bootloader
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={stageOpen} onOpenChange={setStageOpen}>
        <DialogContent
          title={`Stage ${selectedIso.name}?`}
          description={`OSCraft will extract ${selectedIso.name}'s kernel and initrd and stage them with kexec. Nothing boots until you choose to jump.`}
        >
          <dl className={styles.metaList}>
            <div>
              <dt>Kernel</dt>
              <dd className="mono">{selectedIso.kernel}</dd>
            </div>
            <div>
              <dt>Initrd</dt>
              <dd className="mono">{selectedIso.initrd}</dd>
            </div>
          </dl>
          <div className={styles.dialogActions}>
            <DialogClose asChild>
              <Button variant="secondary">Cancel</Button>
            </DialogClose>
            <Button
              variant="primary"
              onClick={() => {
                setStageOpen(false);
                setStageDone(true);
              }}
            >
              Stage ISO
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
