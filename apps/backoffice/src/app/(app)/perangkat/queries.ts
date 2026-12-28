import { queryOptions } from '@tanstack/react-query';
import { api, unwrap } from '../../../lib/api';

export const devicesQuery = queryOptions({
  queryKey: ['devices'],
  queryFn: async () => (await unwrap(api.GET('/devices'))).data,
});
