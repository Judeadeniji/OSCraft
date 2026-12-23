export type PageId =
  | "overview"
  | "drives"
  | "expand"
  | "resize"
  | "btrfs"
  | "boot"
  | "settings";

export type Navigate = (page: PageId) => void;

export interface PageProps {
  onNavigate: Navigate;
}
