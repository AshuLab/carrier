import { createContext, useContext, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { AlertDialog, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from '@/components/ui/alert-dialog';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../../src/client/copy/copy.generated.ts';

type Question = { title: string; detail?: string; /** Drawn under the detail, in a wider dialog. */ more?: ReactNode; /** What its main button says; with none there is only the way back. */ action?: string; /** Another way to do it, answered with `OTHER`. */ other?: string; destructive?: boolean; /** Asks for words too, starting with these. */ text?: string; /** Asks for a day and an hour instead, not before this one; the answer is written as the field does. */ from?: string };
export const OTHER = 'other';
/** Answers the words, empty when it asks for none; undefined when the person said no. */
export type Ask = (question: Question) => Promise<string | undefined>;

const Asking = createContext<Ask>(async () => undefined);
export const useAsk = () => useContext(Asking);

/** Asks the person before something is lost, or for a name. One question at a time: a new one answers no to the one before. */
export function AskProvider({ children }: { children: ReactNode }) {
  const [question, setQuestion] = useState<Question>();
  const [isOpen, setOpen] = useState(false);
  const answer = useRef<(said: string | undefined) => void>(undefined);
  const say = (said: string | undefined) => {
    answer.current?.(said);
    answer.current = undefined;
    setOpen(false);
  };
  const [ask] = useState(() => (next: Question) =>
    new Promise<string | undefined>((resolve) => {
      answer.current?.(undefined);
      answer.current = resolve;
      setQuestion(next);
      setOpen(true);
    }));
  const submit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    event.stopPropagation(); // React sends it through the tree, and this can be inside another form
    say(String(new FormData(event.currentTarget).get('words') ?? ''));
  };
  return (
    <Asking value={ask}>
      {children}
      <AlertDialog open={isOpen} onOpenChange={(open) => open || say(undefined)}>
        <AlertDialogContent className={question?.more ? 'data-[size=default]:sm:max-w-md' : undefined}>
          <form className="contents" onSubmit={submit}>
            <AlertDialogHeader>
              <AlertDialogTitle>{question?.title}</AlertDialogTitle>
              {question?.detail && (
                // what is under the detail is read aloud with it: a list cannot be inside a paragraph
                <AlertDialogDescription className="w-full wrap-anywhere whitespace-pre-line" render={question.more ? <div /> : undefined}>
                  {question.detail}
                  {question.more}
                </AlertDialogDescription>
              )}
            </AlertDialogHeader>
            {question?.text !== undefined && <Input name="words" type={question.from === undefined ? 'text' : 'datetime-local'} min={question.from} required={question.from !== undefined} aria-label={question.title} defaultValue={question.text} autoFocus onFocus={({ target }) => question.from === undefined && target.select()} />}
            <AlertDialogFooter className={question?.other && 'sm:flex-col-reverse'}>
              <AlertDialogCancel type="button">{copy.alertCancel(navigator.language)}</AlertDialogCancel>
              {question?.other && <Button type="button" variant={question.destructive ? 'destructive' : 'outline'} onClick={() => say(OTHER)}>{question.other}</Button>}
              {question?.action && <Button type="submit" variant={question.destructive ? 'destructive' : 'default'}>{question.action}</Button>}
            </AlertDialogFooter>
          </form>
        </AlertDialogContent>
      </AlertDialog>
    </Asking>
  );
}
