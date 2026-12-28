'use client';

import { type ReactNode, useId, useLayoutEffect, useRef } from 'react';

interface DialogProps {
  title: string;
  onClose: () => void;
  /** Selama proses berjalan, Esc tidak menutup dialog. */
  busy?: boolean;
  children: ReactNode;
}

/**
 * Dialog modal bawaan browser: fokus terkurung di dalamnya dan kembali ke tombol pembuka saat
 * ditutup. Terbuka selama komponennya terpasang.
 */
export function Dialog({ title, onClose, busy = false, children }: DialogProps) {
  const ref = useRef<HTMLDialogElement>(null);
  const titleId = useId();

  useLayoutEffect(() => {
    const dialog = ref.current!;
    dialog.showModal();
    return () => dialog.close();
  }, []);

  return (
    <dialog
      ref={ref}
      aria-labelledby={titleId}
      onCancel={(event) => {
        event.preventDefault();
        if (!busy) onClose();
      }}
      onClose={() => {
        // Browser bisa menutup paksa tanpa event cancel, misalnya saat Esc ditekan dua kali.
        if (!ref.current || ref.current.open) return;
        if (busy) ref.current.showModal();
        else onClose();
      }}
      className="m-auto w-[calc(100%-2rem)] max-w-md rounded-lg p-5 text-neutral-900 backdrop:bg-black/50 sm:p-6"
    >
      <h2 id={titleId} className="text-lg font-semibold">
        {title}
      </h2>
      {children}
    </dialog>
  );
}
