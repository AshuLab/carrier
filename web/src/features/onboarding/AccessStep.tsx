import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { Field, FieldContent, FieldDescription, FieldLabel, FieldTitle } from '@/components/ui/field';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { detailOf, shortOf } from '../message/option-words.ts';

const locale = navigator.language;
type Props = { accesses: string[]; chosen?: string; problem?: string; choose(access: string): void };

/** How much an agent can do in a new session. None is marked until the person chooses, and one is recommended. */
export const AccessStep = ({ accesses, chosen, problem, choose }: Props) => (
  <>
    <RadioGroup aria-label={copy.onboardingAccessTitle(locale)} value={chosen ?? null} onValueChange={(access) => choose(access as string)} className="grid gap-3">
      {accesses.map((id) => (
        <FieldLabel key={id} htmlFor={`access-${id}`}>
          <Field orientation="horizontal">
            <FieldContent>
              <FieldTitle>{shortOf('permissionMode', { id, label: id })}{id === 'free' && <Badge variant="success">{copy.onboardingAccessRecommended(locale)}</Badge>}</FieldTitle>
              <FieldDescription>{detailOf('permissionMode', { id, label: id })}</FieldDescription>
            </FieldContent>
            <RadioGroupItem id={`access-${id}`} value={id} />
          </Field>
        </FieldLabel>
      ))}
    </RadioGroup>
    <p className="text-center text-xs text-muted-foreground">{copy.onboardingAccessNote(locale)}</p>
    {problem && <Problem>{problem}</Problem>}
  </>
);
