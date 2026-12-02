import { z } from "zod";
export const profileSchema = z.object({
  id: z.number(),
  email: z.string(),
  first_name: z.string(),
  last_name: z.string(),
  role: z.string(),
  is_verified: z.boolean(),
});
export type Profile = z.infer<typeof profileSchema>;
export const patientSchema = z.object({
  id: z.number(),
  name: z.string(),
  date_of_birth: z.string().nullable(),
  study_start_date: z.string().nullable(),
  admission_date: z.string().nullable(),
  gender: z.string(),
  device_id: z.string().nullable(),
  substance_type: z.string(),
  diagnosis_notes: z.string(),
  notes: z.string(),
  is_active: z.boolean(),
  created_at: z.string(),
  updated_at: z.string(),
});
export type Patient = z.infer<typeof patientSchema>;
export const genderOptions = [
  "",
  "male",
  "female",
  "other",
  "prefer_not_to_say",
];
export const substanceOptions = [
  "",
  "alcohol",
  "opioids",
  "cannabis",
  "stimulants",
  "benzodiazepines",
  "tobacco",
  "polysubstance",
  "other",
];
export const patientFormSchema = z
  .object({
    name: z.string().trim().min(1, "Enter a patient name.").max(255),
    date_of_birth: z.string().nullable(),
    study_start_date: z.string().nullable(),
    admission_date: z.string().nullable(),
    gender: z.enum(["", "male", "female", "other", "prefer_not_to_say"]),
    device_id: z.string().max(100).nullable(),
    substance_type: z.enum([
      "",
      "alcohol",
      "opioids",
      "cannabis",
      "stimulants",
      "benzodiazepines",
      "tobacco",
      "polysubstance",
      "other",
    ]),
    diagnosis_notes: z.string(),
    notes: z.string(),
  })
  .superRefine((v, ctx) => {
    if (
      v.date_of_birth &&
      v.date_of_birth > new Date().toISOString().slice(0, 10)
    )
      ctx.addIssue({
        code: "custom",
        path: ["date_of_birth"],
        message: "Date of birth cannot be in the future.",
      });
  });
export const reviewSchema = z.object({
  status: z.enum(["pending", "approved", "declined"]),
  note: z.string(),
  reviewed_by: z.number().nullable(),
  reviewed_at: z.string().nullable(),
});
export const recordSchema = z
  .object({
    id: z.number(),
    collection_day: z.number(),
    time: z.number(),
    gsr: z.number().nullable(),
    bodyTemp: z.number().nullable(),
    hr: z.number().nullable(),
    validHR: z.number().nullable(),
    spo2: z.number().nullable(),
    validSPO2: z.number().nullable(),
    synced_at: z.string(),
    review: reviewSchema,
  })
  .passthrough();
export type Reading = z.infer<typeof recordSchema>;
export const historySchema = z.object({
  id: z.number(),
  status: z.string(),
  note: z.string(),
  reviewed_by: z.number(),
  reviewed_at: z.string(),
});
export const detailRecordSchema = recordSchema.extend({
  review_history: z.array(historySchema),
});
export const countsSchema = z.object({
  pending: z.number(),
  approved: z.number(),
  declined: z.number(),
});
export const overviewSchema = z.object({
  active_patients: z.number(),
  patients_with_readings: z.number(),
  collection_days: z.number(),
  readings: z.number(),
  review_counts: countsSchema,
  latest_reading_time: z.number().nullable(),
  latest_sync_at: z.string().nullable(),
});
export const statsSchema = z
  .object({
    reading_count: z.number(),
    mean_hr: z.number().nullable(),
    mean_spo2: z.number().nullable(),
    mean_body_temperature: z.number().nullable(),
    mean_gsr: z.number().nullable(),
  })
  .passthrough();
export const patientDashboardSchema = z.object({
  patient_id: z.number(),
  collection_days: z.number(),
  statistics: statsSchema,
  approved_statistics: statsSchema,
  review_counts: countsSchema,
  latest_reading: z
    .object({
      time: z.number(),
      hr: z.number().nullable(),
      validHR: z.number().nullable(),
      spo2: z.number().nullable(),
      validSPO2: z.number().nullable(),
      bodyTemp: z.number().nullable(),
      gsr: z.number().nullable(),
    })
    .passthrough()
    .nullable(),
});
export const daySchema = z.object({
  id: z.number(),
  patient: z.number(),
  date: z.string(),
  day: z.number().nullable(),
  study_day: z.number().nullable(),
  device_id: z.string().nullable(),
  reading_count: z.number(),
});
export const dailySchema = z.object({
  collection_day__date: z.string(),
  reading_count: z.number(),
  mean_hr: z.number().nullable(),
  mean_spo2: z.number().nullable(),
  mean_body_temperature: z.number().nullable(),
  mean_gsr: z.number().nullable(),
});
export const sessionSchema = z.object({
  id: z.number(),
  label: z.string(),
  scheduled_date: z.string().nullable(),
  completed_at: z.string().nullable(),
  context: z.record(z.string(), z.unknown()),
  created_by: z.number(),
  created_at: z.string(),
});
export const followUpSchema = z.object({
  id: z.number(),
  summary: z.string(),
  note: z.string(),
  state: z.enum(["open", "resolved"]),
  created_by: z.number(),
  created_at: z.string(),
  updated_at: z.string(),
});
export const consentSchema = z.object({
  id: z.number(),
  status: z.enum(["documented", "withdrawn"]),
  protocol_version: z.string(),
  note: z.string(),
  recorded_by: z.number(),
  recorded_at: z.string(),
});
export function pageSchema<T extends z.ZodType>(item: T) {
  return z.object({
    count: z.number(),
    next: z.string().nullable(),
    previous: z.string().nullable(),
    results: z.array(item),
  });
}
export type Page<T> = {
  count: number;
  next: string | null;
  previous: string | null;
  results: T[];
};
export const loginSchema = z.object({
  email: z.email("Enter a valid email address."),
  password: z.string().min(1, "Enter your password."),
});
export function formError(error: z.ZodError) {
  return error.issues
    .map((i) => `${i.path.join(" ")}: ${i.message}`)
    .join(" · ");
}
