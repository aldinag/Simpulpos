import type { PipeTransform } from '@nestjs/common';
import type { z } from 'zod';
import { ProblemException } from './problem.js';

/** Pemakaian: `@Body(validate(schema)) body: z.infer<typeof schema>`. */
export const validate = <T extends z.ZodType>(schema: T): PipeTransform<unknown, z.infer<T>> => ({
  transform(value) {
    const result = schema.safeParse(value);
    if (result.success) return result.data;
    throw new ProblemException(400, 'VALIDATION_FAILED', 'Data tidak valid', {
      // Hanya nama field dan jenis kesalahan. Nilai yang dikirim tidak pernah dikembalikan.
      errors: result.error.issues.map((issue) => ({
        field: issue.path.join('.'),
        code: issue.code.toUpperCase(),
      })),
    });
  },
});
