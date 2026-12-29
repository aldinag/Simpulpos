'use client';

import { useRouter } from 'next/navigation';
import { type FormEvent, useEffect, useRef, useState } from 'react';
import { Button, CenteredPage, ErrorText, Field, inputClass } from '../../components/ui';
import { SessionPending } from '../../components/session-pending';
import { session } from '../../lib/api';
import { safeNext } from '../../lib/redirect';
import type { LoginResult } from '../../lib/session';
import { useSession } from '../../lib/use-session';

function loginMessage(result: Exclude<LoginResult, { kind: 'ok' }>): string {
  switch (result.kind) {
    case 'wrong-credentials':
      return 'Email atau password salah.';
    case 'rate-limited': {
      if (!result.retryAfterSeconds) {
        return 'Terlalu banyak percobaan masuk. Tunggu beberapa menit, lalu coba lagi.';
      }
      const minutes = Math.ceil(result.retryAfterSeconds / 60);
      return `Terlalu banyak percobaan masuk. Coba lagi dalam ${minutes} menit.`;
    }
    case 'server':
      return 'Layanan sedang bermasalah. Coba lagi beberapa saat lagi.';
    case 'network':
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet, lalu coba lagi.';
  }
}

export function LoginScreen() {
  const { status, endedBy } = useSession();
  const router = useRouter();

  useEffect(() => {
    if (status !== 'signed-in') return;
    router.replace(safeNext(new URLSearchParams(window.location.search).get('next')));
  }, [status, router]);

  if (status !== 'signed-out') return <SessionPending />;
  return (
    <CenteredPage>
      <h1 className="text-2xl font-semibold">Masuk ke Simpul</h1>
      {endedBy === 'expired' && (
        <p role="status" className="mt-3 text-sm text-neutral-700">
          Sesi Anda sudah berakhir. Masuk lagi untuk melanjutkan.
        </p>
      )}
      <LoginForm />
    </CenteredPage>
  );
}

function LoginForm() {
  const [errors, setErrors] = useState<{ email?: string; password?: string }>({});
  const [failure, setFailure] = useState<string | null>(null);
  const [pending, setPending] = useState(false);
  const [visible, setVisible] = useState(false);
  const email = useRef<HTMLInputElement>(null);
  const password = useRef<HTMLInputElement>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (pending) return;
    const address = email.current!.value.trim();
    const secret = password.current!.value;
    const found = {
      email: !address
        ? 'Email wajib diisi.'
        : /^\S+@\S+$/.test(address)
          ? undefined
          : 'Tulis alamat email lengkap, misalnya nama@toko.id.',
      password: secret ? undefined : 'Password wajib diisi.',
    };
    setErrors(found);
    setFailure(null);
    if (found.email) return email.current!.focus();
    if (found.password) return password.current!.focus();

    setPending(true);
    const result = await session.login(address, secret);
    setPending(false);
    if (result.kind === 'ok') return;
    setFailure(loginMessage(result));
    if (result.kind === 'wrong-credentials') password.current?.select();
  }

  return (
    <form method="post" noValidate onSubmit={submit} className="mt-6 space-y-4">
      {failure && <ErrorText>{failure}</ErrorText>}
      <Field id="email" label="Email" error={errors.email}>
        <input
          ref={email}
          id="email"
          name="email"
          type="email"
          autoComplete="username"
          autoCapitalize="none"
          spellCheck={false}
          maxLength={254}
          aria-invalid={Boolean(errors.email)}
          aria-describedby={errors.email && 'email-error'}
          className={inputClass}
        />
      </Field>
      <Field id="password" label="Password" error={errors.password}>
        <input
          ref={password}
          id="password"
          name="password"
          type={visible ? 'text' : 'password'}
          autoComplete="current-password"
          autoCapitalize="none"
          spellCheck={false}
          maxLength={200}
          aria-invalid={Boolean(errors.password)}
          aria-describedby={errors.password && 'password-error'}
          className={inputClass}
        />
      </Field>
      <label className="flex min-h-11 items-center gap-2 text-sm">
        <input
          type="checkbox"
          checked={visible}
          onChange={(event) => setVisible(event.target.checked)}
          className="size-4 accent-teal-800"
        />
        Tampilkan password
      </label>
      <Button type="submit" variant="primary" aria-disabled={pending} className="w-full">
        {pending ? 'Memeriksa…' : 'Masuk'}
      </Button>
    </form>
  );
}
