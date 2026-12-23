export type PartitionStatus = "healthy" | "system" | "unallocated";

export interface Partition {
  id: string;
  number?: number;
  name: string;
  role: string;
  fstype: string;
  mountpoint?: string;
  sizeGb: number;
  fsSizeGb?: number;
  usedGb?: number;
  status: PartitionStatus;
  boot?: boolean;
  uuid?: string;
  flags?: string;
  mountOptions?: string;
}

export interface DriveHealth {
  temperatureC: number;
  wearPercent?: number;
  spinRpm?: number;
  powerOnHours: number;
  powerCycles: number;
  writtenTb: number;
  reallocatedSectors: number;
  uncorrectableErrors: number;
}

export interface DriveFolder {
  path: string;
  sizeGb: number;
}

export interface Drive {
  id: string;
  name: string;
  model: string;
  device: string;
  bus: string;
  totalGb: number;
  system: boolean;
  status: "healthy";
  serial: string;
  firmware: string;
  link: string;
  formFactor: string;
  sectorSize: string;
  partitionTable: string;
  health: DriveHealth;
  folders: DriveFolder[];
  partitions: Partition[];
}

export const drives: Drive[] = [
  {
    id: "nvme0n1",
    name: "System drive",
    model: "Samsung SSD 990 PRO",
    device: "/dev/nvme0n1",
    bus: "NVMe",
    totalGb: 1000,
    system: true,
    status: "healthy",
    serial: "S6Z1NJ0T812345X",
    firmware: "1B2QJXD7",
    link: "PCIe 4.0 x4",
    formFactor: "M.2 2280",
    sectorSize: "512e",
    partitionTable: "GPT",
    health: {
      temperatureC: 38,
      wearPercent: 2,
      powerOnHours: 1284,
      powerCycles: 312,
      writtenTb: 4.2,
      reallocatedSectors: 0,
      uncorrectableErrors: 0,
    },
    folders: [
      { path: "/home", sizeGb: 34.2 },
      { path: "/var", sizeGb: 20.8 },
      { path: "/usr", sizeGb: 14.6 },
      { path: "/opt", sizeGb: 7.9 },
      { path: "/etc", sizeGb: 2.1 },
    ],
    partitions: [
      {
        id: "nvme0n1p1",
        number: 1,
        name: "Boot files",
        role: "EFI System",
        fstype: "FAT32",
        mountpoint: "/boot/efi",
        sizeGb: 1,
        fsSizeGb: 1,
        usedGb: 0.1,
        status: "healthy",
        boot: true,
        uuid: "A4B2-19C7",
        flags: "boot, esp",
        mountOptions: "rw,relatime,fmask=0022",
      },
      {
        id: "nvme0n1p2",
        number: 2,
        name: "Linux system",
        role: "System",
        fstype: "Btrfs",
        mountpoint: "/",
        sizeGb: 240,
        fsSizeGb: 240,
        usedGb: 86,
        status: "system",
        uuid: "8f2c1d4a-6b0e-4d2c-9f71-3a5e7c1b9d20",
        flags: "system",
        mountOptions: "rw,noatime,compress=zstd:3,subvol=@",
      },
      {
        id: "nvme0n1-gap",
        name: "Unallocated space",
        role: "Free space",
        fstype: "Unallocated",
        sizeGb: 759,
        status: "unallocated",
      },
    ],
  },
  {
    id: "sda",
    name: "Data drive",
    model: "Crucial MX500 2 TB",
    device: "/dev/sda",
    bus: "SATA",
    totalGb: 2000,
    system: false,
    status: "healthy",
    serial: "2234E5A1B2C3",
    firmware: "M3CR046",
    link: "SATA 6.0 Gb/s",
    formFactor: "2.5-inch",
    sectorSize: "512e",
    partitionTable: "GPT",
    health: {
      temperatureC: 32,
      wearPercent: 7,
      powerOnHours: 5420,
      powerCycles: 894,
      writtenTb: 18.6,
      reallocatedSectors: 0,
      uncorrectableErrors: 0,
    },
    folders: [
      { path: "/mnt/data/projects", sizeGb: 412 },
      { path: "/mnt/data/shoots", sizeGb: 318 },
      { path: "/mnt/archive/2024", sizeGb: 184 },
      { path: "/mnt/data/backups", sizeGb: 164 },
      { path: "/mnt/data/cache", sizeGb: 86 },
    ],
    partitions: [
      {
        id: "sda1",
        number: 1,
        name: "Files",
        role: "Filesystem",
        fstype: "ext4",
        mountpoint: "/mnt/data",
        sizeGb: 1600,
        fsSizeGb: 1400,
        usedGb: 980,
        status: "healthy",
        uuid: "c1d4f9e2-3a7b-4e6f-9b21-8d0c5a4e7f13",
        flags: "data",
        mountOptions: "rw,noatime",
      },
      {
        id: "sda2",
        number: 2,
        name: "Archive",
        role: "Filesystem",
        fstype: "XFS",
        mountpoint: "/mnt/archive",
        sizeGb: 400,
        fsSizeGb: 400,
        usedGb: 310,
        status: "healthy",
        uuid: "5b9e8a71-2c4d-4f18-a6e3-7f0d1c9b2a45",
        flags: "data",
        mountOptions: "rw,noatime",
      },
    ],
  },
  {
    id: "sdb",
    name: "Media drive 1",
    model: "WD Red Plus 2 TB",
    device: "/dev/sdb",
    bus: "SATA",
    totalGb: 2000,
    system: false,
    status: "healthy",
    serial: "WD-WCC7K1HQL2P4",
    firmware: "80.00A80",
    link: "SATA 6.0 Gb/s",
    formFactor: "3.5-inch",
    sectorSize: "512e",
    partitionTable: "GPT",
    health: {
      temperatureC: 34,
      spinRpm: 5400,
      powerOnHours: 8920,
      powerCycles: 421,
      writtenTb: 42.8,
      reallocatedSectors: 0,
      uncorrectableErrors: 0,
    },
    folders: [
      { path: "/mnt/media/movies", sizeGb: 612 },
      { path: "/mnt/media/series", sizeGb: 318 },
      { path: "/mnt/media/music", sizeGb: 104 },
      { path: "/mnt/media/podcasts", sizeGb: 28 },
      { path: "/mnt/media/photos", sizeGb: 18 },
    ],
    partitions: [
      {
        id: "sdb1",
        number: 1,
        name: "Media pool",
        role: "Btrfs pool member",
        fstype: "Btrfs",
        mountpoint: "/mnt/media",
        sizeGb: 2000,
        fsSizeGb: 2000,
        usedGb: 1080,
        status: "healthy",
        uuid: "d7e2c4b1-9f8a-4c3d-b2e1-6a0f7d5c8b94",
        flags: "btrfs member",
        mountOptions: "rw,noatime,compress=zstd:3,space_cache=v2",
      },
    ],
  },
  {
    id: "sdc",
    name: "Media drive 2",
    model: "Seagate IronWolf 2 TB",
    device: "/dev/sdc",
    bus: "SATA",
    totalGb: 2000,
    system: false,
    status: "healthy",
    serial: "ZTA1QK4M",
    firmware: "SC60",
    link: "SATA 6.0 Gb/s",
    formFactor: "3.5-inch",
    sectorSize: "512e",
    partitionTable: "GPT",
    health: {
      temperatureC: 35,
      spinRpm: 5900,
      powerOnHours: 7412,
      powerCycles: 366,
      writtenTb: 36.4,
      reallocatedSectors: 0,
      uncorrectableErrors: 0,
    },
    folders: [
      { path: "/mnt/media/movies", sizeGb: 612 },
      { path: "/mnt/media/series", sizeGb: 318 },
      { path: "/mnt/media/music", sizeGb: 104 },
      { path: "/mnt/media/podcasts", sizeGb: 28 },
      { path: "/mnt/media/photos", sizeGb: 18 },
    ],
    partitions: [
      {
        id: "sdc1",
        number: 1,
        name: "Media pool",
        role: "Btrfs pool member",
        fstype: "Btrfs",
        mountpoint: "/mnt/media",
        sizeGb: 2000,
        fsSizeGb: 2000,
        usedGb: 1080,
        status: "healthy",
        uuid: "e8f3d5c2-0a9b-4d4e-c3f2-7b1a8e6d9c05",
        flags: "btrfs member",
        mountOptions: "rw,noatime,compress=zstd:3,space_cache=v2",
      },
    ],
  },
];

export interface ResizableFilesystem {
  id: string;
  mountpoint: string;
  device: string;
  fstype: "ext4" | "XFS";
  sizeGb: number;
  usedGb: number;
  maxSizeGb: number;
}

export const filesystems: ResizableFilesystem[] = [
  {
    id: "data",
    mountpoint: "/mnt/data",
    device: "/dev/sda1",
    fstype: "ext4",
    sizeGb: 1400,
    usedGb: 980,
    maxSizeGb: 1600,
  },
  {
    id: "archive",
    mountpoint: "/mnt/archive",
    device: "/dev/sda2",
    fstype: "XFS",
    sizeGb: 400,
    usedGb: 310,
    maxSizeGb: 400,
  },
];

export interface BtrfsDevice {
  id: string;
  device: string;
  sizeGb: number;
  usedGb: number;
  state: "ready" | "missing";
}

export interface BtrfsPool {
  id: string;
  name: string;
  mountpoint: string;
  devices: BtrfsDevice[];
  rawSizeGb: number;
  usableGb: number;
  usedGb: number;
  profiles: {
    data: string;
    metadata: string;
    system: string;
  };
}

export const pools: BtrfsPool[] = [
  {
    id: "system",
    name: "System pool",
    mountpoint: "/",
    devices: [
      {
        id: "nvme0n1p2",
        device: "/dev/nvme0n1p2",
        sizeGb: 240,
        usedGb: 86,
        state: "ready",
      },
    ],
    rawSizeGb: 240,
    usableGb: 240,
    usedGb: 86,
    profiles: {
      data: "Single",
      metadata: "Single",
      system: "Single",
    },
  },
  {
    id: "media",
    name: "Media pool",
    mountpoint: "/mnt/media",
    devices: [
      {
        id: "sdb1",
        device: "/dev/sdb1",
        sizeGb: 2000,
        usedGb: 1080,
        state: "ready",
      },
      {
        id: "sdc1",
        device: "/dev/sdc1",
        sizeGb: 2000,
        usedGb: 1080,
        state: "ready",
      },
    ],
    rawSizeGb: 4000,
    usableGb: 2000,
    usedGb: 1080,
    profiles: {
      data: "RAID1",
      metadata: "RAID1",
      system: "RAID1",
    },
  },
];

export interface UefiEntry {
  id: string;
  order: string;
  label: string;
  path: string;
  partition: string;
  state: "current" | "ready" | "orphaned" | "external";
}

export const uefiEntries: UefiEntry[] = [
  {
    id: "0001",
    order: "0001",
    label: "Linux Boot Manager",
    path: "\\EFI\\systemd\\systemd-bootx64.efi",
    partition: "/dev/nvme0n1p1",
    state: "current",
  },
  {
    id: "0002",
    order: "0002",
    label: "Ubuntu",
    path: "\\EFI\\ubuntu\\grubx64.efi",
    partition: "/dev/nvme0n1p1",
    state: "orphaned",
  },
  {
    id: "0003",
    order: "0003",
    label: "Fedora",
    path: "\\EFI\\fedora\\shimx64.efi",
    partition: "/dev/nvme0n1p1",
    state: "orphaned",
  },
  {
    id: "0004",
    order: "0004",
    label: "UEFI: SanDisk Extreme",
    path: "\\EFI\\BOOT\\BOOTX64.EFI",
    partition: "USB",
    state: "external",
  },
];

export interface EspFolder {
  path: string;
  sizeMb: number;
  modified: string;
  state: "active" | "orphaned" | "system";
}

export const espFolders: EspFolder[] = [
  {
    path: "/boot/efi/EFI/BOOT",
    sizeMb: 1.8,
    modified: "Installed with system",
    state: "system",
  },
  {
    path: "/boot/efi/EFI/systemd",
    sizeMb: 0.4,
    modified: "Used by current bootloader",
    state: "active",
  },
  {
    path: "/boot/efi/EFI/ubuntu",
    sizeMb: 18.4,
    modified: "Last changed 8 months ago",
    state: "orphaned",
  },
  {
    path: "/boot/efi/EFI/fedora",
    sizeMb: 12.1,
    modified: "Last changed 14 months ago",
    state: "orphaned",
  },
];

export interface IsoImage {
  id: string;
  name: string;
  path: string;
  sizeGb: number;
  flavor: string;
  kernel: string;
  initrd: string;
}

export const isoImages: IsoImage[] = [
  {
    id: "ubuntu",
    name: "Ubuntu 26.04 LTS",
    path: "/home/feranmi/iso/ubuntu-26.04-desktop-amd64.iso",
    sizeGb: 5.8,
    flavor: "Ubuntu",
    kernel: "/casper/vmlinuz",
    initrd: "/casper/initrd",
  },
  {
    id: "arch",
    name: "Arch Linux 2026.12.01",
    path: "/home/feranmi/iso/archlinux-2026.12.01-x86_64.iso",
    sizeGb: 1.4,
    flavor: "Arch Linux",
    kernel: "/arch/boot/x86_64/vmlinuz-linux",
    initrd: "/arch/boot/x86_64/initramfs-linux.img",
  },
];

export interface ActivityItem {
  id: string;
  title: string;
  detail: string;
  time: string;
  tone: "success" | "info" | "neutral";
}

export const activity: ActivityItem[] = [
  {
    id: "scan",
    title: "Drive scan completed",
    detail: "4 drives found, no partition table issues",
    time: "4 minutes ago",
    tone: "success",
  },
  {
    id: "backup",
    title: "Partition table backup saved",
    detail: "GPT headers saved for Samsung SSD 990 PRO",
    time: "Yesterday",
    tone: "info",
  },
  {
    id: "check",
    title: "Boot check completed",
    detail: "EFI System Partition is healthy",
    time: "2 days ago",
    tone: "neutral",
  },
  {
    id: "preview",
    title: "Storage expansion previewed",
    detail: "759 GB unallocated space checked on system drive",
    time: "3 days ago",
    tone: "success",
  },
];

export function formatGb(value: number): string {
  if (value >= 1000) {
    const tb = value / 1000;
    return `${Number.isInteger(tb) ? tb : tb.toFixed(1)} TB`;
  }
  return `${Number.isInteger(value) ? value : value.toFixed(1)} GB`;
}

export function percent(used: number, total: number): number {
  if (total <= 0) return 0;
  return Math.min(100, Math.round((used / total) * 100));
}
