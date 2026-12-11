-- Fase 0: perfil Recepcionista, fuso da clínica e regras de disponibilidade.
UPDATE "User" SET "role" = 'RECEPCIONISTA' WHERE "role" = 'SOCIO';

ALTER TABLE "Clinic" ADD COLUMN "timezone" TEXT NOT NULL DEFAULT 'America/Sao_Paulo';

ALTER TABLE "Setting" ADD COLUMN "workingHours" TEXT NOT NULL DEFAULT '{"0":null,"1":{"open":"07:00","close":"16:30"},"2":{"open":"07:00","close":"16:30"},"3":{"open":"07:00","close":"16:30"},"4":{"open":"07:00","close":"16:30"},"5":{"open":"07:00","close":"16:30"},"6":{"open":"08:00","close":"13:00"}}';
ALTER TABLE "Setting" ADD COLUMN "holidays" TEXT NOT NULL DEFAULT '[]';
ALTER TABLE "Setting" ADD COLUMN "appointmentBufferMinutes" INTEGER NOT NULL DEFAULT 0;
