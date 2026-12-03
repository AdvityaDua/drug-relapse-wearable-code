import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { z } from "zod";
import { get, write } from "../lib/api";
import { ResearchRecording } from "../components/research-recording";
import { daySchema } from "../lib/schemas";
import { Button } from "../components/ui/button";
import {
  Empty,
  ErrorState,
  Loading,
  Status,
  Editor,
} from "../components/common";

const reviewDaySchema = daySchema.extend({
  approved_count: z.number(),
  declined_count: z.number(),
});
type ReviewDay = z.infer<typeof reviewDaySchema>;

export function Records({ id }: { id: number }) {
  const [review, setReview] = useState<{
    day: ReviewDay;
    status: "approved" | "declined";
  } | null>(null);
  const query = useQuery({
    queryKey: ["days", id],
    queryFn: () =>
      get(`/api/data/patients/${id}/days/`, z.array(reviewDaySchema)),
  });
  return (
    <>
      <ResearchRecording id={id} />
      <section className="panel">
        <div className="section-header">
          <div>
            <h2>Collection day reviews</h2>
            <p className="muted text-sm mt-1">
              Approve or decline all uploaded readings for a collection day
              together.
            </p>
          </div>
        </div>
        {query.isLoading ? (
          <Loading />
        ) : query.error ? (
          <ErrorState error={query.error} retry={query.refetch} />
        ) : !query.data?.length ? (
          <Empty
            title="No Nudge collection days"
            description="Collection days will appear when data is uploaded."
          />
        ) : (
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Collection date</th>
                  <th>Study day</th>
                  <th>Readings</th>
                  <th>Review status</th>
                  <th>Actions</th>
                </tr>
              </thead>
              <tbody>
                {query.data.map((day) => {
                  const pending =
                    day.reading_count - day.approved_count - day.declined_count;
                  const status = !day.reading_count
                    ? "No readings"
                    : pending === day.reading_count
                      ? "pending"
                      : day.approved_count === day.reading_count
                        ? "approved"
                        : day.declined_count === day.reading_count
                          ? "declined"
                          : "Mixed";
                  return (
                    <tr key={day.id}>
                      <td>
                        <strong>{day.date}</strong>
                      </td>
                      <td>{day.study_day ?? "—"}</td>
                      <td>{day.reading_count}</td>
                      <td>
                        <Status value={status} />
                        <small className="block muted">
                          {day.approved_count} approved · {day.declined_count}{" "}
                          declined · {pending} pending
                        </small>
                      </td>
                      <td>
                        <div className="row-actions">
                          <Button
                            size="sm"
                            disabled={!day.reading_count}
                            onClick={() =>
                              setReview({ day, status: "approved" })
                            }
                          >
                            Approve day
                          </Button>
                          <Button
                            size="sm"
                            variant="outline"
                            disabled={!day.reading_count}
                            onClick={() =>
                              setReview({ day, status: "declined" })
                            }
                          >
                            Decline day
                          </Button>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
        {review && (
          <Editor
            title={`${review.status === "approved" ? "Approve" : "Decline"} collection day`}
            description={`This applies to all ${review.day.reading_count} currently uploaded readings for ${review.day.date}, replacing previous decisions. Readings uploaded later will be pending.`}
            fields={[
              {
                name: "note",
                label: "Review note",
                type: "textarea",
                maxLength: 2000,
              },
            ]}
            schema={z.object({ note: z.string().max(2000) })}
            submit={(values) =>
              write(`/api/data/patients/${id}/days/${review.day.id}/review/`, {
                ...values,
                status: review.status,
              })
            }
            label={review.status === "approved" ? "Approve day" : "Decline day"}
            onClose={() => setReview(null)}
          />
        )}
      </section>
    </>
  );
}
