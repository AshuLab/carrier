import * as copy from '../../../src/client/copy/copy.generated.ts';

const names: Record<string, string> = {
  js: 'JavaScript', jsx: 'JavaScript', mjs: 'JavaScript', cjs: 'JavaScript', javascript: 'JavaScript', ts: 'TypeScript', tsx: 'TypeScript', typescript: 'TypeScript',
  py: 'Python', python: 'Python', swift: 'Swift', go: 'Go', rs: 'Rust', rust: 'Rust', sh: 'Shell', bash: 'Shell', zsh: 'Shell', shell: 'Shell', console: 'Shell', terminal: 'Shell',
  json: 'JSON', jsonc: 'JSON', yaml: 'YAML', yml: 'YAML', sql: 'SQL', java: 'Java', kt: 'Kotlin', kotlin: 'Kotlin', rb: 'Ruby', ruby: 'Ruby', c: 'C', cpp: 'C++', diff: 'Diff', patch: 'Diff', html: 'HTML', css: 'CSS', md: 'Markdown', markdown: 'Markdown', mermaid: 'Mermaid',
};

/** What a language is called: by its name, by the word the block gave when it is not known, or just code. */
export const codeName = (language: string, locale: string) => (language === '' || language === 'text' ? copy.chatCodeName(locale) : (names[language.toLowerCase()] ?? language));
