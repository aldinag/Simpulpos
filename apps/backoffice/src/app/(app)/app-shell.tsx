'use client';

import { useMutation, useQuery } from '@tanstack/react-query';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { type ReactNode, useEffect } from 'react';
import { SessionPending } from '../../components/session-pending';
import { Button, CenteredPage, ErrorText, Retry } from '../../components/ui';
import { api, errorMessage, session, unwrap } from '../../lib/api';
import { canAnywhere } from '../../lib/permissions';
import { loginPath } from '../../lib/redirect';
import { useSession } from '../../lib/use-session';
import { MeProvider } from './me';

const PAGES = [
  { href: '/', label: 'Beranda' },
  { href: '/perangkat', label: 'Perangkat', permission: 'device.manage' },
];

export function AppShell({ children }: { children: ReactNode }) {
  const { status, endedBy } = useSession();
  const router = useRouter();

  useEffect(() => {
    if (status !== 'signed-out') return;
    // Setelah keluar dengan sengaja, orang berikutnya tidak perlu dibawa ke halaman tadi.
    const from = window.location.pathname + window.location.search;
    router.replace(endedBy === 'logout' ? '/login' : loginPath(from));
  }, [status, endedBy, router]);

  if (status !== 'signed-in') return <SessionPending />;
  return <SignedIn>{children}</SignedIn>;
}

function SignedIn({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const me = useQuery({ queryKey: ['me'], queryFn: () => unwrap(api.GET('/me')) });
  const logout = useMutation({ mutationFn: () => session.logout() });

  const signOut = (
    <Button onClick={() => logout.mutate()} disabled={logout.isPending} className="shrink-0">
      {logout.isPending ? 'Keluar…' : 'Keluar'}
    </Button>
  );
  const signOutError = logout.isError && (
    <ErrorText>Anda belum keluar. {errorMessage(logout.error)}</ErrorText>
  );

  if (!me.data) {
    return (
      <CenteredPage>
        {me.isError ? (
          <div className="space-y-4">
            <Retry message={errorMessage(me.error)} onRetry={() => void me.refetch()} />
            {signOut}
            {signOutError}
          </div>
        ) : (
          <p role="status" className="text-neutral-700">
            Memuat…
          </p>
        )}
      </CenteredPage>
    );
  }

  const profile = me.data;
  const pages = PAGES.filter((p) => !p.permission || canAnywhere(profile, p.permission));
  return (
    <div className="md:flex md:min-h-dvh">
      <a
        href="#isi"
        className="sr-only focus:not-sr-only focus:absolute focus:top-2 focus:left-2 focus:bg-white focus:p-2"
      >
        Langsung ke isi
      </a>
      <header className="border-b border-neutral-300 bg-neutral-50 md:flex md:w-60 md:shrink-0 md:flex-col md:border-r md:border-b-0">
        <div className="flex items-center justify-between gap-4 px-4 py-3 md:contents">
          <div className="min-w-0 md:px-5 md:pt-6 md:pb-4">
            <p className="font-semibold wrap-break-word">{profile.tenant.name}</p>
            <p className="text-sm wrap-break-word text-neutral-700">{profile.user.full_name}</p>
          </div>
          <div className="md:order-last md:mt-auto md:p-5">{signOut}</div>
        </div>
        <nav aria-label="Menu utama" className="px-2 md:px-3">
          <ul className="flex md:flex-col md:gap-1">
            {pages.map(({ href, label }) => (
              <li key={href}>
                <Link
                  href={href}
                  aria-current={pathname === href ? 'page' : undefined}
                  className="flex min-h-11 items-center border-b-2 border-transparent px-3 text-sm hover:bg-neutral-200 aria-[current=page]:border-teal-800 aria-[current=page]:font-semibold md:rounded-r-md md:border-b-0 md:border-l-4"
                >
                  {label}
                </Link>
              </li>
            ))}
          </ul>
        </nav>
      </header>
      <main id="isi" tabIndex={-1} className="min-w-0 flex-1 px-4 py-6 md:px-8 md:py-8">
        {signOutError && <div className="mb-6 max-w-xl">{signOutError}</div>}
        <MeProvider value={profile}>{children}</MeProvider>
      </main>
    </div>
  );
}
