-- v1.2.0: settings JSON persistidos (playbook/quickReplies/aiAgent/autopilot) + leads do funil.
ALTER TABLE "Setting" ADD COLUMN "playbook" TEXT NOT NULL DEFAULT '{"pb1":true,"pb2":true,"pb3":true,"pb4":true,"pb5":true,"pb6":true}';
ALTER TABLE "Setting" ADD COLUMN "quickReplies" TEXT NOT NULL DEFAULT '[]';
ALTER TABLE "Setting" ADD COLUMN "aiAgent" TEXT NOT NULL DEFAULT '{"prompt":"","guardrails":{"g1":true,"g2":true,"g3":true,"g4":true,"g5":true,"g6":true,"g7":true,"g8":true,"g9":true,"g10":true},"channels":{"whatsapp":false,"instagram":false,"webchat":false,"telegram":false},"knowledge":[],"tone":{"formality":35,"warmth":85,"length":40,"emoji":55},"procedures":[],"versions":[]}';
ALTER TABLE "Setting" ADD COLUMN "autopilotMode" TEXT NOT NULL DEFAULT 'full';
ALTER TABLE "Setting" ADD COLUMN "autopilotOptions" TEXT NOT NULL DEFAULT '{"confidence":70,"offhours":true,"followup":true,"remind":true}';

CREATE TABLE "Lead" (
    "id" TEXT NOT NULL PRIMARY KEY,
    "clinicId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "desc" TEXT NOT NULL DEFAULT '',
    "value" INTEGER NOT NULL DEFAULT 0,
    "stage" TEXT NOT NULL DEFAULT 'lead',
    "phone" TEXT NOT NULL DEFAULT '',
    "createdAt" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" DATETIME NOT NULL,
    CONSTRAINT "Lead_clinicId_fkey" FOREIGN KEY ("clinicId") REFERENCES "Clinic" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "Lead_clinicId_stage_idx" ON "Lead"("clinicId", "stage");
