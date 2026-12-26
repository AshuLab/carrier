export type DemoState = 'needs' | 'working' | 'done'

export type DemoSession = {
  title: string
  agent: string
  host: string
  state: DemoState
  asked: string
  said: string
  command?: string
  result: string
  allowed?: boolean
}

// Made-up sessions for the demo of the Home.
export const demoSessions = (): DemoSession[] => [
  {
    title: 'Fix the login redirect', agent: 'Claude Code', host: 'This Mac', state: 'needs',
    asked: 'After login people land on the home page. Send them back to where they were.',
    said: 'The callback dropped the return address. I fixed it and want to run the tests.',
    command: 'pnpm test --filter auth',
    result: 'The tests pass. Login now goes back to the page you came from.',
  },
  {
    title: 'Speed up the search', agent: 'Codex', host: 'Mac Studio', state: 'needs',
    asked: 'Search feels slow on big projects. Find out why.',
    said: 'It reads every row on each key press. I added an index and want to measure it.',
    command: 'pnpm bench search',
    result: 'Search no longer scans the table. The change is ready for you to read.',
  },
  {
    title: 'Update the dependencies', agent: 'Claude Code', host: 'Linux box', state: 'needs',
    asked: 'Update what is safe to update and open a pull request.',
    said: 'Everything builds with the new versions. I am ready to push the branch.',
    command: 'git push origin chore/dependencies',
    result: 'Pushed, and the pull request is open.',
  },
  {
    title: 'Write the API guide', agent: 'Antigravity', host: 'This Mac', state: 'working',
    asked: 'Write a short guide to our API for new people.',
    said: 'I am reading the routes to list what each one takes and returns.',
    result: '',
  },
  {
    title: 'Fix the flaky test', agent: 'Codex', host: 'Mac Studio', state: 'done',
    asked: 'The upload test fails now and then. Fix it.',
    said: 'It depended on the order of two requests.',
    result: 'The test now waits for both, so the order does not matter.',
  },
]
