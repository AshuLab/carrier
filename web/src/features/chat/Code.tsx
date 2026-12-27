import { CodeText } from '@/components/CodeText';
import { CodeBlock, CodeBlockActions, CodeBlockCopyButton, CodeBlockLine } from '@/components/ui/code-block';
import { useHighlightedCode } from '@/hooks/use-highlighted-code';

export function Code({ value, language }: { value: string; language: string }) {
  const lines = useHighlightedCode(value, language);
  return (
    <CodeBlock>
      <CodeBlockActions><CodeBlockCopyButton value={value} /></CodeBlockActions>
      <CodeText>{lines.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText>
    </CodeBlock>
  );
}
