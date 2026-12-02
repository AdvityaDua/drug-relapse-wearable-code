import { useId } from "react";
export function TrendChart({
  values,
  labels,
  title,
  unit,
}: {
  values: (number | null)[];
  labels: string[];
  title: string;
  unit: string;
}) {
  const uid = useId();
  const valid = values.filter(
    (v): v is number => v !== null && Number.isFinite(v),
  );
  if (!valid.length)
    return (
      <div className="chart-empty">
        No valid {title.toLowerCase()} observations in this view.
      </div>
    );
  const min = Math.min(...valid) - 1,
    max = Math.max(...valid) + 1;
  const y = (v: number) => 130 - ((v - min) / (max - min)) * 100;
  const x = (i: number) => 40 + (i * 460) / Math.max(1, values.length - 1);
  const paths: string[] = [];
  let part = "";
  values.forEach((v, i) => {
    if (v === null) {
      if (part) paths.push(part);
      part = "";
    } else part += `${part ? "L" : "M"}${x(i)},${y(v)} `;
  });
  if (part) paths.push(part);
  return (
    <svg
      viewBox="0 0 540 174"
      className="trend-chart"
      role="img"
      aria-labelledby={uid}
    >
      <title id={uid}>
        {title} daily averages in {unit}. Values:{" "}
        {values
          .map(
            (v, i) =>
              `${labels[i]}: ${v === null ? "unavailable" : v.toFixed(1)}`,
          )
          .join("; ")}
      </title>
      {[0, 1, 2].map((i) => (
        <g key={i}>
          <line
            x1="40"
            y1={30 + i * 50}
            x2="510"
            y2={30 + i * 50}
            stroke="var(--border)"
            strokeDasharray="3 4"
          />
          <text x="4" y={34 + i * 50} className="chart-label">
            {(max - (i * (max - min)) / 2).toFixed(0)}
          </text>
        </g>
      ))}
      {paths.map((d, i) => (
        <path
          key={i}
          d={d}
          fill="none"
          stroke="var(--primary)"
          strokeWidth="2.5"
        />
      ))}
      {values.map(
        (v, i) =>
          v !== null && (
            <circle key={i} cx={x(i)} cy={y(v)} r="3.5" fill="var(--primary)" />
          ),
      )}
      {labels.map(
        (label, i) =>
          (i === 0 || i === labels.length - 1 || labels.length <= 6) && (
            <text
              key={i}
              x={x(i)}
              y="160"
              textAnchor="middle"
              className="chart-label"
            >
              {label.slice(5)}
            </text>
          ),
      )}
    </svg>
  );
}
