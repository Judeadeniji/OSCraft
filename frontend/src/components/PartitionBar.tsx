import styles from "./partitions.module.css";
import { formatGb } from "@/data/mock";

export type PartitionKind = "boot" | "system" | "data" | "unallocated" | "new";

export interface PartitionSegment {
  id: string;
  label: string;
  sizeGb: number;
  kind: PartitionKind;
  usedGb?: number;
}

interface PartitionBarProps {
  segments: PartitionSegment[];
  caption: string;
  compact?: boolean;
  legend?: boolean;
}

const kindClass: Record<PartitionKind, string> = {
  boot: styles.boot,
  system: styles.system,
  data: styles.data,
  unallocated: styles.unallocated,
  new: styles.new,
};

export function PartitionBar({
  segments,
  caption,
  compact = false,
  legend = true,
}: PartitionBarProps) {
  const total = segments.reduce((sum, segment) => sum + segment.sizeGb, 0);

  return (
    <div className={styles.root}>
      <div
        className={`${styles.bar} ${compact ? styles.barCompact : ""}`}
        role="img"
        aria-label={`${caption}. ${segments
          .map((segment) => {
            const used =
              segment.usedGb !== undefined ? `, ${formatGb(segment.usedGb)} used` : "";
            return `${segment.label}, ${formatGb(segment.sizeGb)}${used}`;
          })
          .join(". ")}.`}
      >
        {segments.map((segment) => {
          const share = total > 0 ? segment.sizeGb / total : 0;
          const showLabel = !compact && share > 0.13;
          const usedShare =
            segment.usedGb !== undefined && segment.sizeGb > 0
              ? Math.min(100, (segment.usedGb / segment.sizeGb) * 100)
              : 0;
          return (
            <div
              key={segment.id}
              title={`${segment.label}: ${formatGb(segment.sizeGb)}${
                segment.usedGb !== undefined ? ` (${formatGb(segment.usedGb)} used)` : ""
              }`}
              className={`${styles.segment} ${kindClass[segment.kind]} ${
                showLabel ? "" : styles.segmentNarrow
              }`}
              style={{ flexGrow: segment.sizeGb }}
            >
              {usedShare > 0 && segment.kind !== "unallocated" ? (
                <span
                  className={styles.usedFill}
                  style={{ width: `${usedShare}%` }}
                  aria-hidden="true"
                />
              ) : null}
              {showLabel ? (
                <span className={styles.segmentLabel}>
                  <span className={styles.segmentName}>{segment.label}</span>
                  <span className={styles.segmentSize}>{formatGb(segment.sizeGb)}</span>
                </span>
              ) : null}
            </div>
          );
        })}
      </div>
      {!compact && legend ? (
        <div className={styles.legend}>
          {segments.map((segment) => (
            <span key={segment.id} className={styles.legendItem}>
              <span className={`${styles.swatch} ${kindClass[segment.kind]}`} />
              <span className={styles.legendLabel}>{segment.label}</span>
              <span className={styles.legendSize}>{formatGb(segment.sizeGb)}</span>
            </span>
          ))}
        </div>
      ) : null}
    </div>
  );
}

export default PartitionBar;
