import type { ReactNode } from 'react';
import { CodePanel } from '@/components/CodePanel';
import { CodeText } from '@/components/CodeText';
import { codeName } from '@/components/code-names';
import { CodeBlockLine } from '@/components/ui/code-block';
import { useHighlightedCode } from '@/hooks/use-highlighted-code';

export function Code({ value, language, note }: { value: string; language: string; note?: ReactNode }) {
  const lines = useHighlightedCode(value, language);
  return (
    <CodePanel title={codeName(language, navigator.language)} copies={value} note={note}>
      <CodeText>{lines.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText>
    </CodePanel>
  );
}
