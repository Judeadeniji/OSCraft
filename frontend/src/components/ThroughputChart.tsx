import { useEffect, useRef, useState, type PointerEvent } from "react";
import styles from "./throughput-chart.module.css";

interface Sample {
  read: number;
  write: number;
}

interface ChartProfile {
  readBase: number;
  writeBase: number;
  yMax: number;
  ticks: [number, number, number];
}

interface ThroughputChartProps {
  seed?: number;
}

const SAMPLE_COUNT = 44;
const WIDTH = 520;
const HEIGHT = 132;
const PAD_LEFT = 32;
const PAD_RIGHT = 6;
const PAD_TOP = 6;
const PAD_BOTTOM = 18;
const PLOT_WIDTH = WIDTH - PAD_LEFT - PAD_RIGHT;
const PLOT_HEIGHT = HEIGHT - PAD_TOP - PAD_BOTTOM;

const profiles: ChartProfile[] = [
  { readBase: 164, writeBase: 52, yMax: 320, ticks: [0, 160, 320] },
  { readBase: 94, writeBase: 30, yMax: 200, ticks: [0, 100, 200] },
  { readBase: 54, writeBase: 18, yMax: 120, ticks: [0, 60, 120] },
  { readBase: 48, writeBase: 16, yMax: 120, ticks: [0, 60, 120] },
];

function clamp(value: number, min: number, max: number) {
  return Math.min(max, Math.max(min, value));
}

function profileFor(seed: number): ChartProfile {
  const index = ((seed % profiles.length) + profiles.length) % profiles.length;
  return profiles[index];
}

function seededRandom(seed: number) {
  let state = (seed + 1) * 0x9e3779b1;
  return () => {
    state += 0x6d2b79f5;
    let value = Math.imul(state ^ (state >>> 15), 1 | state);
    value ^= value + Math.imul(value ^ (value >>> 7), 61 | value);
    return ((value ^ (value >>> 14)) >>> 0) / 4294967296;
  };
}

function buildHistory(profile: ChartProfile, seed: number): Sample[] {
  const random = seededRandom(seed);
  let read = profile.readBase;
  let write = profile.writeBase;
  const maxRead = profile.yMax * 0.92;
  const maxWrite = profile.yMax * 0.45;
  return Array.from({ length: SAMPLE_COUNT }, (_, index) => {
    const wave = Math.sin(index / 5 + seed) * profile.yMax * 0.06;
    const secondWave = Math.sin(index / 11 + seed * 0.7) * profile.yMax * 0.03;
    read = clamp(
      read + (random() - 0.5) * profile.readBase * 0.22,
      profile.readBase * 0.55,
      profile.readBase * 1.35,
    );
    write = clamp(
      write + (random() - 0.5) * profile.writeBase * 0.3,
      profile.writeBase * 0.4,
      profile.writeBase * 1.8,
    );
    return {
      read: Math.round(clamp(read + wave + secondWave, profile.readBase * 0.3, maxRead)),
      write: Math.round(clamp(write + wave * 0.3, 6, maxWrite)),
    };
  });
}

function nextSample(previous: Sample, tick: number, profile: ChartProfile, seed: number): Sample {
  const maxRead = profile.yMax * 0.92;
  const maxWrite = profile.yMax * 0.45;
  const targetRead = profile.readBase + Math.sin(tick / 4 + seed) * profile.readBase * 0.16;
  const targetWrite = profile.writeBase + Math.cos(tick / 6 + seed) * profile.writeBase * 0.22;
  const read =
    previous.read + (targetRead - previous.read) * 0.16 + (Math.random() - 0.5) * profile.readBase * 0.24;
  const write =
    previous.write + (targetWrite - previous.write) * 0.16 + (Math.random() - 0.5) * profile.writeBase * 0.32;
  return {
    read: Math.round(clamp(read, profile.readBase * 0.25, maxRead)),
    write: Math.round(clamp(write, 6, maxWrite)),
  };
}

function xFor(index: number) {
  return PAD_LEFT + (index / (SAMPLE_COUNT - 1)) * PLOT_WIDTH;
}

function yFor(value: number, yMax: number) {
  return PAD_TOP + PLOT_HEIGHT - (value / yMax) * PLOT_HEIGHT;
}

function pathFor(samples: Sample[], key: keyof Sample, yMax: number) {
  return samples
    .map(
      (sample, index) =>
        `${index === 0 ? "M" : "L"} ${xFor(index).toFixed(1)} ${yFor(sample[key], yMax).toFixed(1)}`,
    )
    .join(" ");
}

export function ThroughputChart({ seed = 0 }: ThroughputChartProps) {
  const profile = profileFor(seed);
  const [samples, setSamples] = useState<Sample[]>(() => buildHistory(profile, seed));
  const [hoverIndex, setHoverIndex] = useState<number | null>(null);
  const tickRef = useRef(0);

  useEffect(() => {
    const timer = window.setInterval(() => {
      if (document.hidden) return;
      tickRef.current += 1;
      const tick = tickRef.current;
      setSamples((current) => [
        ...current.slice(1),
        nextSample(current[current.length - 1], tick, profile, seed),
      ]);
    }, 1200);
    return () => window.clearInterval(timer);
  }, [profile, seed]);

  const latest = samples[samples.length - 1];
  const active = hoverIndex !== null ? samples[hoverIndex] : latest;
  const secondsAgo =
    hoverIndex !== null
      ? Math.round(((SAMPLE_COUNT - 1 - hoverIndex) / (SAMPLE_COUNT - 1)) * 60)
      : null;

  const readPath = pathFor(samples, "read", profile.yMax);
  const writePath = pathFor(samples, "write", profile.yMax);

  const handlePointerMove = (event: PointerEvent<SVGSVGElement>) => {
    const rect = event.currentTarget.getBoundingClientRect();
    const localX = ((event.clientX - rect.left) / rect.width) * WIDTH;
    const progress = clamp((localX - PAD_LEFT) / PLOT_WIDTH, 0, 1);
    setHoverIndex(Math.round(progress * (SAMPLE_COUNT - 1)));
  };

  return (
    <figure className={styles.root} aria-label="Live disk throughput for the last 60 seconds">
      <dl className={styles.readout}>
        <div className={styles.metric}>
          <dt>
            <span className={`${styles.swatch} ${styles.readSwatch}`} aria-hidden="true" />
            Read
          </dt>
          <dd>
            <span className={styles.value}>{active.read}</span>
            <span className={styles.unit}>MB/s</span>
          </dd>
        </div>
        <div className={styles.metric}>
          <dt>
            <span className={`${styles.swatch} ${styles.writeSwatch}`} aria-hidden="true" />
            Write
          </dt>
          <dd>
            <span className={styles.value}>{active.write}</span>
            <span className={styles.unit}>MB/s</span>
          </dd>
        </div>
        {secondsAgo !== null ? (
          <div className={styles.window}>{secondsAgo === 0 ? "Now" : `${secondsAgo}s ago`}</div>
        ) : null}
      </dl>

      <div className={styles.chart}>
        <svg
          viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
          className={styles.svg}
          role="img"
          aria-label={`Disk throughput chart. Current read ${latest.read} megabytes per second, write ${latest.write} megabytes per second, scaled to ${profile.yMax} megabytes per second.`}
          onPointerMove={handlePointerMove}
          onPointerLeave={() => setHoverIndex(null)}
        >
          {profile.ticks.map((tick) => {
            const y = yFor(tick, profile.yMax);
            return (
              <g key={tick}>
                <line
                  x1={PAD_LEFT}
                  x2={WIDTH - PAD_RIGHT}
                  y1={y}
                  y2={y}
                  className={styles.gridLine}
                />
                <text x={PAD_LEFT - 5} y={y + 3} textAnchor="end" className={styles.axisText}>
                  {tick}
                </text>
              </g>
            );
          })}

          <text x={PAD_LEFT} y={HEIGHT - 4} textAnchor="start" className={styles.axisText}>
            -60s
          </text>
          <text
            x={WIDTH - PAD_RIGHT}
            y={HEIGHT - 4}
            textAnchor="end"
            className={styles.axisText}
          >
            now
          </text>

          <path d={writePath} className={styles.writeLine} />
          <path d={readPath} className={styles.readLine} />

          {hoverIndex !== null ? (
            <g aria-hidden="true">
              <line
                x1={xFor(hoverIndex)}
                x2={xFor(hoverIndex)}
                y1={PAD_TOP}
                y2={PAD_TOP + PLOT_HEIGHT}
                className={styles.cursorLine}
              />
              <circle
                cx={xFor(hoverIndex)}
                cy={yFor(samples[hoverIndex].write, profile.yMax)}
                r="3"
                className={styles.writeDot}
              />
              <circle
                cx={xFor(hoverIndex)}
                cy={yFor(samples[hoverIndex].read, profile.yMax)}
                r="3"
                className={styles.readDot}
              />
            </g>
          ) : null}
        </svg>
      </div>
    </figure>
  );
}

export default ThroughputChart;
