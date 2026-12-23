import type { ComponentType, ReactNode } from "react";
import styles from "./metric-card.module.css";

export type MetricTone = "neutral" | "accent" | "success" | "warning" | "teal";

interface MetricCardProps {
  label: string;
  value: string;
  detail?: string;
  icon: ComponentType<{ size?: number; strokeWidth?: number }>;
  tone?: MetricTone;
}

const toneClass: Record<MetricTone, string> = {
  neutral: styles.toneNeutral,
  accent: styles.toneAccent,
  success: styles.toneSuccess,
  warning: styles.toneWarning,
  teal: styles.toneTeal,
};

export function MetricCard({
  label,
  value,
  detail,
  icon: Icon,
  tone = "neutral",
}: MetricCardProps) {
  return (
    <div className={styles.card}>
      <span className={`${styles.icon} ${toneClass[tone]}`} aria-hidden="true">
        <Icon size={17} strokeWidth={1.75} />
      </span>
      <div className={styles.copy}>
        <span className={styles.label}>{label}</span>
        <span className={styles.value}>{value}</span>
        {detail ? <span className={styles.detail}>{detail}</span> : null}
      </div>
    </div>
  );
}

export function MetricGrid({ children }: { children: ReactNode }) {
  return <div className={styles.grid}>{children}</div>;
}
