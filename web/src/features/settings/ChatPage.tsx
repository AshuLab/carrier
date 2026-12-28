import { RowGroup } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { diffWords } from '../files/diff-words.ts';
import { messageWidths } from '../../core/chat/look.ts';
import { ConversationPreview } from './ConversationPreview.tsx';
import { choicesOf, SelectRow, SliderRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function ChatPage({ preferences, platform }: SettingsProps) {
  const { 'chat.toolOutput': tools } = usePreferences(preferences);
  return (
    <>
      <RowGroup title={copy.chatSettingsMessageBox(locale)}>
        <SelectRow preferences={preferences} name="chat.sendKey" title={copy.chatSettingsSendWith(locale)} detail={copy.chatSettingsSendWithDetail(locale)} choices={choicesOf({ return: copy.chatSettingsKeyReturn(locale), commandReturn: platform.mac ? copy.chatSettingsKeyCommandReturn(locale) : `Ctrl+${copy.chatSettingsKeyReturn(locale)}` })} />
        <SelectRow preferences={preferences} name="chat.whileWorking" title={copy.chatSettingsWhileWorking(locale)} detail={copy.chatSettingsWhileWorkingDetail(locale)} choices={choicesOf({ steer: copy.chatSettingsSteer(locale), queue: copy.chatSettingsQueueIt(locale), interrupt: copy.chatSettingsInterrupt(locale) })} />
        <SwitchRow preferences={preferences} name="chat.checkSpelling" title={copy.chatSettingsCheckSpelling(locale)} detail={copy.chatSettingsCheckSpellingDetail(locale)} />
        <SwitchRow preferences={preferences} name="chat.showsContextUsage" title={copy.chatSettingsContextAndLimits(locale)} detail={copy.chatSettingsContextAndLimitsDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.chatSettingsConversation(locale)}>
        <SwitchRow preferences={preferences} name="chat.followOutput" title={copy.chatSettingsFollowOutput(locale)} detail={copy.chatSettingsFollowOutputDetail(locale)} />
        <SelectRow preferences={preferences} name="chat.toolOutput" title={copy.chatSettingsToolOutput(locale)} detail={copy.chatSettingsToolOutputDetail(locale)} choices={choicesOf({ hidden: copy.choiceToolsHidden(locale), collapsed: copy.choiceToolsCollapsed(locale), expanded: copy.choiceToolsExpanded(locale) })} />
        <SwitchRow preferences={preferences} name="chat.opensFailedCalls" disabled={tools !== 'collapsed'} title={copy.chatSettingsOpenFailed(locale)} detail={tools === 'collapsed' ? copy.chatSettingsOpenFailedDetail(locale) : copy.chatSettingsOpenFailedOff(locale)} />
        <SelectRow preferences={preferences} name="chat.diffStyle" title={copy.chatSettingsDiffStyle(locale)} detail={copy.chatSettingsDiffStyleDetail(locale)} choices={choicesOf(diffWords)} />
        <SelectRow preferences={preferences} name="chat.outputLength" title={copy.chatSettingsOutputLength(locale)} detail={copy.chatSettingsOutputLengthDetail(locale)} choices={[20, 50, 100].map((lines) => ({ value: lines, words: copy.choiceOutputLines(locale, { lines }) }))} />
        <SwitchRow preferences={preferences} name="chat.showReasoning" title={copy.chatSettingsShowReasoning(locale)} detail={copy.chatSettingsShowReasoningDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.chatSettingsLayout(locale)}>
        <SliderRow preferences={preferences} name="chat.textSize" title={copy.chatSettingsTextSize(locale)} detail={copy.chatSettingsTextSizeDetail(locale)} min={11} max={20} words={(size) => `${size} pt`} />
        <SelectRow preferences={preferences} name="chat.lineSpacing" title={copy.chatSettingsLineSpacing(locale)} detail={copy.chatSettingsLineSpacingDetail(locale)} choices={choicesOf({ tight: copy.choiceLineTight(locale), normal: copy.choiceLineNormal(locale), loose: copy.choiceLineLoose(locale) })} />
        <SelectRow preferences={preferences} name="chat.messageSpacing" title={copy.chatSettingsMessageSpacing(locale)} detail={copy.chatSettingsMessageSpacingDetail(locale)} choices={choicesOf({ compact: copy.choiceSpacingCompact(locale), comfortable: copy.choiceSpacingComfortable(locale), spacious: copy.choiceSpacingSpacious(locale) })} />
        <SelectRow preferences={preferences} name="appearance.messageWidth" title={copy.chatSettingsMessageWidth(locale)} detail={copy.chatSettingsMessageWidthDetail(locale)} choices={choicesOf({ narrow: copy.choiceWidthNarrow(locale), medium: copy.choiceWidthMedium(locale), wide: copy.choiceWidthWide(locale), ultraWide: copy.choiceWidthUltraWide(locale), widest: copy.choiceWidthWidest(locale) }).map(({ value, words }) => ({ value, words: copy.chatSettingsWidthOption(locale, { title: words, points: messageWidths[value] }) }))} />
      </RowGroup>
      <RowGroup title={copy.chatSettingsUnderAnswer(locale)}>
        <SelectRow preferences={preferences} name="chat.footerShows" title={copy.chatSettingsFooterShows(locale)} detail={copy.chatSettingsFooterShowsDetail(locale)} choices={choicesOf({ hover: copy.choiceFooterShowsHover(locale), last: copy.choiceFooterShowsLast(locale), always: copy.choiceFooterShowsAlways(locale) })} />
        <SelectRow preferences={preferences} name="chat.footerNumbers" title={copy.chatSettingsFooterNumbers(locale)} detail={copy.chatSettingsFooterNumbersDetail(locale)} choices={choicesOf({ context: copy.choiceFooterNumbersContext(locale), read: copy.choiceFooterNumbersRead(locale), none: copy.choiceFooterNumbersNone(locale) })} />
        <SwitchRow preferences={preferences} name="chat.footerDuration" title={copy.chatSettingsFooterDuration(locale)} detail={copy.chatSettingsFooterDurationDetail(locale)} />
        <SwitchRow preferences={preferences} name="chat.footerTime" title={copy.chatSettingsFooterTime(locale)} detail={copy.chatSettingsFooterTimeDetail(locale)} />
        <ConversationPreview preferences={preferences} />
      </RowGroup>
      <RowGroup title={copy.chatSettingsSessions(locale)}>
        <SwitchRow preferences={preferences} name="chat.confirmDelete" title={copy.chatSettingsAskBeforeDeleting(locale)} detail={copy.chatSettingsAskBeforeDeletingDetail(locale)} />
      </RowGroup>
    </>
  );
}
