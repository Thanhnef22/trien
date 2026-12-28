import { Injectable } from '@nestjs/common';
import { PrismaService } from '../database/prisma.service';
import type { User } from '../generated/prisma/client';

@Injectable()
export class UsersService {
  constructor(private readonly prisma: PrismaService) {}

  rename(id: string, displayName: string): Promise<User> {
    return this.prisma.user.update({ where: { id }, data: { displayName } });
  }

  /** Xóa thật. Database tự xóa theo mọi dữ liệu của người đó. */
  async remove(id: string): Promise<void> {
    await this.prisma.user.deleteMany({ where: { id } });
  }
}
