import { SearchIcon } from '@/components/icons';
import { Checkbox } from '@/components/ui/checkbox';
import { Combobox, ComboboxContent, ComboboxEmpty, ComboboxInput, ComboboxItem, ComboboxList } from '@/components/ui/combobox';
import { Field, FieldDescription, FieldError, FieldGroup, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Select, SelectContent, SelectGroup, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Slider } from '@/components/ui/slider';
import { Switch } from '@/components/ui/switch';
import { Textarea } from '@/components/ui/textarea';
import { SearchSelect } from '@/components/SearchSelect';
import { useState } from 'react';
import { Piece } from './Piece.tsx';

const models = [{ label: 'Opus', value: 'opus' }, { label: 'Sonnet', value: 'sonnet' }, { label: 'Haiku', value: 'haiku' }];
const branches = ['main', 'feat/web', 'feat/desktop', 'fix/audio'];

function LongList() {
  const [model, setModel] = useState('opus');
  return <SearchSelect takesTyped label="Model" value={model} choices={models.map(({ value, label }) => ({ value, words: label }))} choose={setModel} />;
}

export function Fields() {
  return (
    <>
      <Piece name="Field, Input, Textarea">
        <FieldGroup className="max-w-sm">
          <Field>
            <FieldLabel htmlFor="name">Name</FieldLabel>
            <Input id="name" placeholder="My session" />
            <FieldDescription>Shown in the sidebar.</FieldDescription>
          </Field>
          <Field data-invalid>
            <FieldLabel htmlFor="branch">Branch</FieldLabel>
            <Input id="branch" defaultValue="bad name" aria-invalid />
            <FieldError>A branch cannot have spaces.</FieldError>
          </Field>
          <Field>
            <FieldLabel htmlFor="instructions">Instructions</FieldLabel>
            <Textarea id="instructions" />
          </Field>
        </FieldGroup>
      </Piece>
      <Piece name="Search">
        <InputGroup className="max-w-sm">
          <InputGroupAddon><SearchIcon /></InputGroupAddon>
          <InputGroupInput aria-label="Search" placeholder="Search sessions" />
        </InputGroup>
      </Piece>
      <Piece name="Select, SearchSelect, Combobox">
        <Select items={models} defaultValue="opus">
          <SelectTrigger className="w-40" aria-label="Model"><SelectValue /></SelectTrigger>
          <SelectContent>
            <SelectGroup>{models.map(({ label, value }) => <SelectItem key={value} value={value}>{label}</SelectItem>)}</SelectGroup>
          </SelectContent>
        </Select>
        <LongList />
        <Combobox items={branches}>
          <ComboboxInput aria-label="Branch" placeholder="Find a branch" />
          <ComboboxContent>
            <ComboboxEmpty>No branch found.</ComboboxEmpty>
            <ComboboxList>{(branch: string) => <ComboboxItem key={branch} value={branch}>{branch}</ComboboxItem>}</ComboboxList>
          </ComboboxContent>
        </Combobox>
      </Piece>
      <Piece name="Switch, Checkbox, Radio, Slider">
        <Field orientation="horizontal" className="w-auto"><Switch id="sounds" defaultChecked /><FieldLabel htmlFor="sounds">Sounds</FieldLabel></Field>
        <Field orientation="horizontal" className="w-auto"><Checkbox id="keep" defaultChecked /><FieldLabel htmlFor="keep">Keep the audio</FieldLabel></Field>
        <RadioGroup defaultValue="queue" className="w-auto grid-flow-col" aria-label="While it works">
          <Field orientation="horizontal"><RadioGroupItem value="queue" id="queue" /><FieldLabel htmlFor="queue">Queue</FieldLabel></Field>
          <Field orientation="horizontal"><RadioGroupItem value="steer" id="steer" /><FieldLabel htmlFor="steer">Steer</FieldLabel></Field>
        </RadioGroup>
        <div className="w-48"><Slider defaultValue={[40]} aria-label="Volume" /></div>
      </Piece>
    </>
  );
}
