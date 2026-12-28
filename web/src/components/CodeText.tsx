import { createContext, useContext, type ComponentProps } from 'react';
import { CodeBlockContent } from '@/components/ui/code-block';

/** How the person reads code: long lines cut in two, and numbers beside them. */
export const CodeReading = createContext({ wrap: true, lineNumbers: false });

/** The lines of a code block in the size and the way the person chose. */
export const CodeText = (props: ComponentProps<'pre'>) => <CodeBlockContent {...useContext(CodeReading)} className="text-(length:--code-size) leading-(--code-line)" {...props} />;
