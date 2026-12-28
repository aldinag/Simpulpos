import createClient from 'openapi-fetch';
import type { components, paths } from './schema.js';

export type Schemas = components['schemas'];

export const createApiClient = (baseUrl: string) => createClient<paths>({ baseUrl });
