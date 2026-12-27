import { CheckIcon, FileCodeIcon, GitBranchIcon, TerminalIcon, XIcon } from '@/components/icons';
import { Attachment, AttachmentAction, AttachmentActions, AttachmentContent, AttachmentDescription, AttachmentGroup, AttachmentMedia, AttachmentTitle } from '@/components/ui/attachment';
import { Bubble, BubbleContent } from '@/components/ui/bubble';
import { CodeBlock, CodeBlockActions, CodeBlockContent, CodeBlockCopyButton, CodeBlockHeader, CodeBlockLine, CodeBlockTitle } from '@/components/ui/code-block';
import { Marker, MarkerContent, MarkerIcon } from '@/components/ui/marker';
import { Message, MessageContent, MessageFooter } from '@/components/ui/message';
import { MessageScroller, MessageScrollerButton, MessageScrollerContent, MessageScrollerItem, MessageScrollerProvider, MessageScrollerViewport } from '@/components/ui/message-scroller';
import { Questionnaire, QuestionnaireActions, QuestionnaireChoice, QuestionnaireChoices, QuestionnaireInput, QuestionnaireItem, QuestionnaireSkip, QuestionnaireSubmit, QuestionnaireTitle } from '@/components/ui/questionnaire';
import { Spinner } from '@/components/ui/spinner';
import { FoldCard, FoldRow } from '@/components/FoldCard';
import { useHighlightedCode } from '@/hooks/use-highlighted-code';
import { Piece } from './Piece.tsx';

const code = "const scheme = preferences.state()['appearance.colorScheme'];\nif (scheme === 'dark') turnDark();";

function Code() {
  const lines = useHighlightedCode(code, 'ts');
  return (
    <CodeBlock>
      <CodeBlockHeader>
        <CodeBlockTitle><FileCodeIcon /> color-scheme.ts</CodeBlockTitle>
        <CodeBlockActions><CodeBlockCopyButton value={code} /></CodeBlockActions>
      </CodeBlockHeader>
      <CodeBlockContent>{lines.map((line, index) => <CodeBlockLine key={index}>{line}</CodeBlockLine>)}</CodeBlockContent>
    </CodeBlock>
  );
}

function Steps() {
  return (
    <FoldCard status="done" title="Ran 2 commands" time="4s" startsOpen>
      <FoldRow status="done" title="pnpm typecheck" />
      <FoldRow status="failed" title="pnpm test" />
    </FoldCard>
  );
}

export function Chat() {
  return (
    <>
      <Piece name="Message scroller, Message, Bubble, Marker, Code block">
        <div className="h-120 w-full rounded-lg border p-4">
          <MessageScrollerProvider autoScroll>
            <MessageScroller>
              <MessageScrollerViewport>
                <MessageScrollerContent>
                  <MessageScrollerItem messageId="1" scrollAnchor>
                    <Message align="end"><MessageContent><Bubble align="end"><BubbleContent>Make the page follow the system's colors.</BubbleContent></Bubble><MessageFooter>10:42</MessageFooter></MessageContent></Message>
                  </MessageScrollerItem>
                  <MessageScrollerItem messageId="2"><Steps /></MessageScrollerItem>
                  <MessageScrollerItem messageId="3">
                    <Message><MessageContent><Bubble variant="ghost"><BubbleContent>It reads the choice of the person first.</BubbleContent></Bubble><Code /></MessageContent></Message>
                  </MessageScrollerItem>
                  <MessageScrollerItem messageId="4"><Marker variant="separator"><MarkerIcon><GitBranchIcon /></MarkerIcon><MarkerContent>Now with another agent</MarkerContent></Marker></MessageScrollerItem>
                </MessageScrollerContent>
              </MessageScrollerViewport>
              <MessageScrollerButton />
            </MessageScroller>
          </MessageScrollerProvider>
        </div>
      </Piece>
      <Piece name="Questionnaire">
        <Questionnaire className="max-w-md" items={[{ name: 'base', required: true }]} onSubmit={(event) => event.preventDefault()}>
          <QuestionnaireItem name="base" required>
            <QuestionnaireTitle>Which tests should I run?</QuestionnaireTitle>
            <QuestionnaireChoices>
              <QuestionnaireChoice value="changed">The ones of what changed</QuestionnaireChoice>
              <QuestionnaireChoice value="all">All of them</QuestionnaireChoice>
              <QuestionnaireInput aria-label="Another answer" placeholder="Another answer" />
            </QuestionnaireChoices>
          </QuestionnaireItem>
          <QuestionnaireActions><QuestionnaireSkip /><QuestionnaireSubmit>Answer</QuestionnaireSubmit></QuestionnaireActions>
        </Questionnaire>
      </Piece>
      <Piece name="Attachment">
        <AttachmentGroup>
          {(['done', 'uploading', 'error'] as const).map((state) => (
            <Attachment key={state} state={state}>
              <AttachmentMedia>{state === 'uploading' ? <Spinner /> : <FileCodeIcon />}</AttachmentMedia>
              <AttachmentContent><AttachmentTitle>notes.md</AttachmentTitle><AttachmentDescription>{state}</AttachmentDescription></AttachmentContent>
              <AttachmentActions><AttachmentAction aria-label="Remove notes.md"><XIcon /></AttachmentAction></AttachmentActions>
            </Attachment>
          ))}
        </AttachmentGroup>
      </Piece>
    </>
  );
}
