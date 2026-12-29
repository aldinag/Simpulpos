import type { ButtonHTMLAttributes, ReactNode } from 'react';

const VARIANTS = {
  primary: 'bg-teal-800 text-white hover:bg-teal-900',
  secondary: 'border border-neutral-400 bg-white hover:bg-neutral-100',
  danger: 'bg-red-700 text-white hover:bg-red-800',
};

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: keyof typeof VARIANTS;
}

export function Button({ variant = 'secondary', className = '', ...props }: ButtonProps) {
  return (
    <button
      type="button"
      className={`min-h-11 rounded-md px-4 text-sm font-medium disabled:cursor-not-allowed disabled:opacity-60 ${VARIANTS[variant]} ${className}`}
      {...props}
    />
  );
}

export const inputClass =
  'mt-1 block min-h-11 w-full rounded-md border border-neutral-500 bg-white px-3 text-base aria-invalid:border-red-700';

interface FieldProps {
  id: string;
  label: string;
  error?: string;
  children: ReactNode;
}

/** Input di dalamnya memakai `id` yang sama dan `aria-describedby` = `${id}-error`. */
export function Field({ id, label, error, children }: FieldProps) {
  return (
    <div>
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      {children}
      {error && (
        <p id={`${id}-error`} className="mt-1 text-sm text-red-700">
          {error}
        </p>
      )}
    </div>
  );
}

export function ErrorText({ children }: { children: ReactNode }) {
  return (
    <p role="alert" className="border-l-4 border-red-700 bg-red-50 px-3 py-2 text-sm text-red-900">
      {children}
    </p>
  );
}

/** Keadaan gagal yang bisa dicoba lagi. */
export function Retry({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <div className="max-w-md space-y-4">
      <ErrorText>{message}</ErrorText>
      <Button onClick={onRetry}>Coba lagi</Button>
    </div>
  );
}

export function CenteredPage({ children }: { children: ReactNode }) {
  return <main className="mx-auto w-full max-w-sm px-4 py-16 sm:py-24">{children}</main>;
}
