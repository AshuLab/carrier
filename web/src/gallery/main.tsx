import { useState, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import '../index.css';
import { Providers } from '@/components/Providers';
import { Button } from '@/components/ui/button';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { Actions } from './Actions.tsx';
import { Carrier } from './Carrier.tsx';
import { Chat } from './Chat.tsx';
import { Fields } from './Fields.tsx';
import { Structure } from './Structure.tsx';
import { Windows } from './Windows.tsx';

const groups: Record<string, () => ReactNode> = { Carrier, Actions, Fields, Windows, Structure, Chat };

function Gallery() {
  const [isDark, setDark] = useState(matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.classList.toggle('dark', isDark);
  return (
    <main className="mx-auto max-w-4xl p-8">
      <Tabs defaultValue="Carrier">
        <div className="flex items-center justify-between">
          <TabsList>
            {Object.keys(groups).map((name) => <TabsTrigger key={name} value={name}>{name}</TabsTrigger>)}
          </TabsList>
          <Button variant="outline" onClick={() => setDark(!isDark)}>{isDark ? 'Light' : 'Dark'}</Button>
        </div>
        {Object.entries(groups).map(([name, Group]) => (
          <TabsContent key={name} value={name} className="flex flex-col gap-8 pt-6"><Group /></TabsContent>
        ))}
      </Tabs>
    </main>
  );
}

createRoot(document.getElementById('root')!).render(<Providers><Gallery /></Providers>);
