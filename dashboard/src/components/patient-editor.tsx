import { Editor, type Field } from "./common";
import {
  patientFormSchema,
  genderOptions,
  substanceOptions,
  type Patient,
} from "../lib/schemas";
import { write } from "../lib/api";
const label = (s: string) =>
  s
    ? s.replaceAll("_", " ").replace(/^./, (v) => v.toUpperCase())
    : "Not specified";
const fields: Field[] = [
  { name: "name", label: "Full name", required: true, maxLength: 255 },
  { name: "date_of_birth", label: "Date of birth", type: "date" },
  { name: "admission_date", label: "Admission date", type: "date", hint: "EMA day 1 is the admission date." },
  {
    name: "gender",
    label: "Gender",
    options: genderOptions.map((value) => ({ value, label: label(value) })),
  },
  { name: "device_id", label: "Wearable device ID", maxLength: 100 },
  {
    name: "study_start_date",
    label: "Study start date",
    type: "date",
    hint: "Enter the confirmed enrollment date.",
  },
  {
    name: "substance_type",
    label: "Primary substance",
    options: substanceOptions.map((value) => ({ value, label: label(value) })),
  },
  { name: "diagnosis_notes", label: "Clinical history", type: "textarea" },
  { name: "notes", label: "General notes", type: "textarea" },
];
export function PatientEditor({
  patient,
  onClose,
}: {
  patient?: Patient;
  onClose: () => void;
}) {
  return (
    <Editor
      title={patient ? "Edit patient" : "Add a patient"}
      description="Patient records are shared across authenticated doctors."
      fields={fields}
      initial={patient || {}}
      schema={patientFormSchema}
      submit={(values) =>
        write(
          patient ? `/api/auth/patients/${patient.id}/` : "/api/auth/patients/",
          values,
          patient ? "PUT" : "POST",
        )
      }
      label={patient ? "Save changes" : "Create patient"}
      onClose={onClose}
    />
  );
}
