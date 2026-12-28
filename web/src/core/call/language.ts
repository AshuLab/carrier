// The languages of a call and what Carrier says by itself in each: the ones of the Mac app (`CarrierCore/Call/CallLanguage.swift`). They are not in the copy, which is only in English and Spanish.

/** The ones the listening models and a voice model share. */
export const callLanguages = ['es', 'en', 'fr', 'de', 'it', 'pt', 'ru'] as const;
export type CallLanguage = (typeof callLanguages)[number];
const isCallLanguage = (language: string): language is CallLanguage => callLanguages.some((one) => one === language);

/** The language of a call: the chosen one, or this client's when it is one of them, or English. */
export function callLanguage(saved: string, preferred: string): CallLanguage {
  const own = preferred.slice(0, 2);
  return isCallLanguage(saved) ? saved : isCallLanguage(own) ? own : 'en';
}

type Phrases = {
  stopped: string;
  allowMe: string;
  untitled: string;
  moments: string[];
  notSent(reason: string): string;
  failed(reason: string): string;
  needsYou(title: string): string;
  finished(title: string): string;
  /** What a voice says to be chosen. */
  sample(name: string): string;
};
export const callPhrases: Record<CallLanguage, Phrases> = {
  es: {
    stopped: 'Listo, paré.', allowMe: 'Necesito tu permiso para seguir. Puedes contestarlo en la llamada.', untitled: 'sin título',
    moments: ['Voy a mirar.', 'A ver.', 'Un segundo.'],
    notSent: (reason) => `No pude mandar el mensaje. ${reason}`, failed: (reason) => `El proveedor falló. ${reason}`,
    needsYou: (title) => `La sesión ${title} necesita tu permiso.`, finished: (title) => `La sesión ${title} terminó.`,
    sample: (name) => `Hola, soy ${name}. Hay dos sesiones trabajando y una te está esperando.`,
  },
  en: {
    stopped: 'Done, stopped.', allowMe: 'I need your permission to go on. You can answer it on the call.', untitled: 'with no title',
    moments: ['Let me look.', 'Let me see.', 'One second.'],
    notSent: (reason) => `I could not send the message. ${reason}`, failed: (reason) => `The provider failed. ${reason}`,
    needsYou: (title) => `The session ${title} needs your permission.`, finished: (title) => `The session ${title} finished.`,
    sample: (name) => `Hi, I am ${name}. Two sessions are working and one is waiting for you.`,
  },
  fr: {
    stopped: "C'est arrêté.", allowMe: "J'ai besoin de ton autorisation pour continuer. Tu peux répondre pendant l'appel.", untitled: 'sans titre',
    moments: ['Je regarde.', 'Voyons.', 'Une seconde.'],
    notSent: (reason) => `Je n'ai pas pu envoyer le message. ${reason}`, failed: (reason) => `Le fournisseur a échoué. ${reason}`,
    needsYou: (title) => `La session ${title} a besoin de ton autorisation.`, finished: (title) => `La session ${title} est terminée.`,
    sample: (name) => `Bonjour, je suis ${name}. Deux sessions travaillent et une t'attend.`,
  },
  de: {
    stopped: 'Erledigt, angehalten.', allowMe: 'Ich brauche deine Erlaubnis, um weiterzumachen. Du kannst im Anruf antworten.', untitled: 'ohne Titel',
    moments: ['Ich schaue nach.', 'Mal sehen.', 'Einen Moment.'],
    notSent: (reason) => `Ich konnte die Nachricht nicht senden. ${reason}`, failed: (reason) => `Der Anbieter ist ausgefallen. ${reason}`,
    needsYou: (title) => `Die Sitzung ${title} braucht deine Erlaubnis.`, finished: (title) => `Die Sitzung ${title} ist fertig.`,
    sample: (name) => `Hallo, ich bin ${name}. Zwei Sitzungen arbeiten und eine wartet auf dich.`,
  },
  it: {
    stopped: 'Fatto, mi fermo.', allowMe: 'Mi serve il tuo permesso per continuare. Puoi rispondere nella chiamata.', untitled: 'senza titolo',
    moments: ['Ora guardo.', 'Vediamo.', 'Un secondo.'],
    notSent: (reason) => `Non è stato possibile inviare il messaggio. ${reason}`, failed: (reason) => `Il fornitore ha dato errore. ${reason}`,
    needsYou: (title) => `La sessione ${title} ha bisogno del tuo permesso.`, finished: (title) => `La sessione ${title} è terminata.`,
    sample: (name) => `Ciao, sono ${name}. Ci sono due sessioni al lavoro e una ti sta aspettando.`,
  },
  pt: {
    stopped: 'Pronto, parei.', allowMe: 'Preciso da sua permissão para continuar. Você pode responder na chamada.', untitled: 'sem título',
    moments: ['Vou olhar.', 'Vamos ver.', 'Um segundo.'],
    notSent: (reason) => `Não consegui enviar a mensagem. ${reason}`, failed: (reason) => `O provedor falhou. ${reason}`,
    needsYou: (title) => `A sessão ${title} precisa da sua permissão.`, finished: (title) => `A sessão ${title} terminou.`,
    sample: (name) => `Olá, eu sou ${name}. Há duas sessões trabalhando e uma está esperando por você.`,
  },
  ru: {
    stopped: 'Готово, остановлено.', allowMe: 'Чтобы продолжить, нужно твоё разрешение. Ответить можно прямо в звонке.', untitled: 'без названия',
    moments: ['Сейчас посмотрю.', 'Так, посмотрим.', 'Секунду.'],
    notSent: (reason) => `Не получилось отправить сообщение. ${reason}`, failed: (reason) => `Ошибка провайдера. ${reason}`,
    needsYou: (title) => `Сессии ${title} нужно твоё разрешение.`, finished: (title) => `Сессия ${title} закончила работу.`,
    sample: (name) => `Привет, это ${name}. Две сессии работают, а одна ждёт тебя.`,
  },
};
