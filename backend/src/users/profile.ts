import type { User } from '../generated/prisma/client';

export interface Profile {
  id: string;
  email: string;
  displayName: string;
}

/** Phần thông tin người dùng được phép rời khỏi server. */
export function toProfile({ id, email, displayName }: User): Profile {
  return { id, email, displayName };
}
