import type { PipeTransform } from '@nestjs/common';
import { z } from 'zod';
import { notFound, ProblemException } from './problem.js';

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

/** ID di path. Yang bentuknya bukan UUID pasti tidak ada, jadi dijawab 404. */
export const uuidParam: PipeTransform<unknown, string> = {
  transform(value) {
    const result = z.guid().safeParse(value);
    if (!result.success) throw notFound();
    return result.data.toLowerCase();
  },
};

/** Nama yang diketik pengguna. Karakter kontrol ditolak karena PostgreSQL menolak NUL. */
export const textSchema = (min: number, max: number) =>
  z
    .string()
    .trim()
    .min(min)
    .max(max)
    .regex(/^\P{Cc}*$/u);
