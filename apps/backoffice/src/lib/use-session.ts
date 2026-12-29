import { useSyncExternalStore } from 'react';
import { session } from './api';
import { INITIAL_SESSION } from './session';

export const useSession = () =>
  useSyncExternalStore(session.subscribe, session.getState, () => INITIAL_SESSION);
