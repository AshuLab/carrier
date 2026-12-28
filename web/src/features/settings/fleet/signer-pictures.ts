import { createContext, useEffect, useState } from 'react';
import { identityKey, type Identity } from '../../../core/settings/identities.ts';
import { useResource } from '../../useResource.ts';
import type { SettingsProps } from '../settings-props.ts';

/** The picture of each identity, by its key: a bot's is the one of its GitHub App. */
export const SignerPictures = createContext<ReadonlyMap<string, string>>(new Map());
let kept: ReadonlyMap<string, string> = new Map(); // so going from a page to another draws no letters first

export function useSignerPictures({ settings, ask }: Pick<SettingsProps, 'settings' | 'ask'>) {
  const { value: bots } = useResource(settings.bots);
  const { value: setup } = useResource(settings.setup);
  const [pictures, setPictures] = useState(kept);
  useEffect(() => {
    const read = (identity: Identity, of: Parameters<typeof ask<'githubPicture'>>[1]['of']) => ask('githubPicture', { of }).then(({ picture }) => {
      if (picture !== null) setPictures(kept = new Map(kept).set(identityKey(identity), picture));
    }, () => {}); // its letters stay
    for (const { name, appId } of bots?.agents ?? []) if (appId != null) void read({ kind: 'forge', agent: name }, { appId: String(appId) });
    if (setup?.login) void read({ kind: 'gh' }, { login: setup.login });
  }, [ask, bots, setup]);
  return pictures;
}
