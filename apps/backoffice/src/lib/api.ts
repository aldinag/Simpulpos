import { createApiClient } from '@simpul/contracts';

export const api = createApiClient(
  process.env.NEXT_PUBLIC_API_URL ?? 'http://localhost:3001/api/v1',
);
