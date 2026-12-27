import { FolderIcon, MessageSquareIcon } from '@/components/icons';
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from '@/components/ui/accordion';
import { Avatar, AvatarFallback } from '@/components/ui/avatar';
import { Breadcrumb, BreadcrumbItem, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator } from '@/components/ui/breadcrumb';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Item, ItemActions, ItemContent, ItemDescription, ItemGroup, ItemMedia, ItemTitle } from '@/components/ui/item';
import { ResizableHandle, ResizablePanel, ResizablePanelGroup } from '@/components/ui/resizable';
import { ScrollArea } from '@/components/ui/scroll-area';
import { Separator } from '@/components/ui/separator';
import { Sidebar, SidebarContent, SidebarGroup, SidebarGroupContent, SidebarGroupLabel, SidebarMenu, SidebarMenuBadge, SidebarMenuButton, SidebarMenuItem, SidebarProvider } from '@/components/ui/sidebar';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Piece } from './Piece.tsx';

const sessions = ['Fix the audio', 'Web components', 'Release notes'];

export function Structure() {
  return (
    <>
      <Piece name="Sidebar, Resizable, Scroll area">
        <div className="h-64 w-full"><ResizablePanelGroup orientation="horizontal" className="rounded-lg border">
          <ResizablePanel defaultSize="35%">
            <SidebarProvider className="h-full min-h-0">
              <Sidebar collapsible="none" className="w-full">
                <SidebarContent>
                  <SidebarGroup>
                    <SidebarGroupLabel>carrier</SidebarGroupLabel>
                    <SidebarGroupContent>
                      <SidebarMenu>
                        {sessions.map((name, index) => (
                          <SidebarMenuItem key={name}>
                            <SidebarMenuButton isActive={index === 1}><MessageSquareIcon /> {name}</SidebarMenuButton>
                            {index === 0 && <SidebarMenuBadge>2</SidebarMenuBadge>}
                          </SidebarMenuItem>
                        ))}
                      </SidebarMenu>
                    </SidebarGroupContent>
                  </SidebarGroup>
                </SidebarContent>
              </Sidebar>
            </SidebarProvider>
          </ResizablePanel>
          <ResizableHandle withHandle />
          <ResizablePanel>
            <ScrollArea className="h-full"><div className="p-4 text-sm">{Array.from({ length: 30 }, (_, line) => <p key={line}>Line {line + 1}</p>)}</div></ScrollArea>
          </ResizablePanel>
        </ResizablePanelGroup></div>
      </Piece>
      <Piece name="Card, Item, Avatar, Separator">
        <Card className="w-full">
          <CardHeader><CardTitle>Accounts</CardTitle><CardDescription>Who does the work.</CardDescription></CardHeader>
          <CardContent>
            <ItemGroup>
              <Item>
                <ItemMedia><Avatar><AvatarFallback>CL</AvatarFallback></Avatar></ItemMedia>
                <ItemContent><ItemTitle>Claude</ItemTitle><ItemDescription>Signed in</ItemDescription></ItemContent>
                <ItemActions><Button size="sm" variant="outline">Change</Button></ItemActions>
              </Item>
              <Separator />
              <Item>
                <ItemMedia variant="icon"><FolderIcon /></ItemMedia>
                <ItemContent><ItemTitle>carrier</ItemTitle><ItemDescription>3 sessions</ItemDescription></ItemContent>
              </Item>
            </ItemGroup>
          </CardContent>
        </Card>
      </Piece>
      <Piece name="Accordion">
        <Accordion defaultValue={['work']}>
          <AccordionItem value="work"><AccordionTrigger>Work</AccordionTrigger><AccordionContent>Two agents at a time.</AccordionContent></AccordionItem>
          <AccordionItem value="review"><AccordionTrigger>Review</AccordionTrigger><AccordionContent>Another account reviews.</AccordionContent></AccordionItem>
        </Accordion>
      </Piece>
      <Piece name="Breadcrumb, Table">
        <Breadcrumb><BreadcrumbList><BreadcrumbItem>web</BreadcrumbItem><BreadcrumbSeparator /><BreadcrumbItem><BreadcrumbPage>src</BreadcrumbPage></BreadcrumbItem></BreadcrumbList></Breadcrumb>
        <Table>
          <TableHeader><TableRow><TableHead>Model</TableHead><TableHead>Tokens</TableHead></TableRow></TableHeader>
          <TableBody><TableRow><TableCell>Opus</TableCell><TableCell>120,000</TableCell></TableRow></TableBody>
        </Table>
      </Piece>
    </>
  );
}
