import { HttpStatus } from '@nestjs/common';
import { z } from 'zod';
import { ApiError } from './api-error';

export const idSchema = z.uuid().toLowerCase();

/** Không tồn tại và thuộc về người khác dùng chung một lỗi. */
export const notFound = () =>
  new ApiError(HttpStatus.NOT_FOUND, {
    code: 'not_found',
    message: 'Record does not exist',
  });
