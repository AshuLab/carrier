import { clipboard } from 'electron';
import type { Delivered } from '../../../web/src/platform/desktop-bridge.ts';
import { macScript } from './mac-script.ts';

// Pastes a text where the cursor is in the app in front, by the rules of the Mac app (docs/macos/dictation.md, docs/research/global-dictation-input.md):
// what is in the field is never read, a password is never pasted in, and the clipboard goes back as it was unless the person copied something meanwhile.
const script = `
ObjC.import('AppKit');
ObjC.import('CoreGraphics');
ObjC.bindFunction('AXIsProcessTrusted', ['bool', []]);
ObjC.bindFunction('IsSecureEventInputEnabled', ['bool', []]);
ObjC.bindFunction('AXUIElementCreateSystemWide', ['id', []]);
ObjC.bindFunction('AXUIElementCopyAttributeValue', ['int', ['id', 'id', 'id*']]);
ObjC.bindFunction('AXUIElementIsAttributeSettable', ['int', ['id', 'id', 'bool*']]);
const read = (element, name) => {
  const found = Ref();
  return $.AXUIElementCopyAttributeValue(element, $(name), found) === 0 ? found[0] : undefined;
};
const place = () => {
  if ($.AXIsProcessTrusted() === false) return 'noPermission';
  if ($.IsSecureEventInputEnabled()) return 'secureField';
  const field = read($.AXUIElementCreateSystemWide(), 'AXFocusedUIElement');
  if (field === undefined) return 'noField';
  if (ObjC.unwrap(read(field, 'AXSubrole')) === 'AXSecureTextField') return 'secureField';
  const canSet = Ref();
  const takesText = ($.AXUIElementIsAttributeSettable(field, $('AXValue'), canSet) === 0 && canSet[0]) || read(field, 'AXSelectedTextRange') !== undefined;
  return ['AXTextField', 'AXTextArea', 'AXComboBox'].includes(ObjC.unwrap(read(field, 'AXRole'))) && takesText ? 'pasted' : 'noField';
};
const paste = (text) => {
  const modifiers = (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20);
  for (let tries = 0; tries < 50 && (Number($.CGEventSourceFlagsState(0)) & modifiers) !== 0; tries += 1) delay(0.02);
  const board = $.NSPasteboard.generalPasteboard;
  const saved = (ObjC.unwrap(board.pasteboardItems) || []).map((item) => ObjC.unwrap(item.types).map((type) => [type, item.dataForType(type)]).filter(([, data]) => data.isNil() === false));
  board.prepareForNewContentsWithOptions(1);
  board.setStringForType(text, $.NSPasteboardTypeString);
  board.setDataForType($.NSData.data, $('org.nspasteboard.TransientType'));
  const written = Number(board.changeCount);
  for (const isDown of [true, false]) {
    const press = $.CGEventCreateKeyboardEvent($.CGEventSourceCreate(-1), 9, isDown);
    $.CGEventSetFlags(press, 1 << 20);
    $.CGEventPost(0, press);
  }
  delay(0.2);
  if (Number(board.changeCount) !== written) return;
  board.clearContents;
  board.writeObjects($(saved.map((parts) => {
    const item = $.NSPasteboardItem.alloc.init;
    for (const [type, data] of parts) item.setDataForType(data, type);
    return item;
  })));
};
const text = $.NSString.alloc.initWithDataEncoding($.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile, 4);
const where = place();
if (where === 'pasted') paste(text);
where;
`;

const outcomes: Delivered[] = ['pasted', 'noField', 'noPermission', 'secureField'];
/** What was not pasted stays in the clipboard. */
export async function pasteText(text: string): Promise<Delivered> {
  const said = process.platform === 'darwin' ? await macScript(script, text) : undefined;
  const outcome = outcomes.find((one) => one === said) ?? 'copied';
  if (outcome !== 'pasted') clipboard.writeText(text);
  return outcome;
}
