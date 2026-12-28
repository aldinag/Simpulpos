import { Field, inputClass } from '../../../components/ui';

interface DeviceNameFieldProps {
  value: string;
  onChange: (value: string) => void;
  invalid: boolean;
}

export function DeviceNameField({ value, onChange, invalid }: DeviceNameFieldProps) {
  return (
    <Field
      id="device-name"
      label="Nama perangkat"
      error={invalid ? 'Nama perangkat wajib diisi.' : undefined}
    >
      <input
        id="device-name"
        value={value}
        onChange={(event) => onChange(event.target.value)}
        maxLength={60}
        autoComplete="off"
        aria-invalid={invalid}
        aria-describedby={invalid ? 'device-name-error' : undefined}
        className={inputClass}
      />
    </Field>
  );
}
