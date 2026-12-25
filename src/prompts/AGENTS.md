# src/prompts

What the agents are told, one file per part.
`build-prompt.ts` joins `intro.ts` (role, rules, earlier turns), one stage (`triage.ts`, which also has refine, `ship.ts`, `fix.ts`, `review.ts`, `lead.ts`) and `result.ts` (the JSON contract).
To change what an agent is asked, edit the stage file.
