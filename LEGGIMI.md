# Jarvis per iPhone: progetto di prova

Questa prova verifica tre cose sul tuo iPhone:

1. l'app nativa apre l'interfaccia HTML di Jarvis;
2. l'app passa dati al widget sulla Home (App Group);
3. le notifiche locali funzionano.

Se passano tutte e tre, la strada è aperta e si porta dentro il Jarvis vero.

## 1. Caricare il progetto su GitHub

1. Su github.com: **New repository** → nome `jarvis-ios` → **Public** (così le compilazioni sono gratis e illimitate) → **Create**.
2. Nella pagina del repository: **uploading an existing file** → trascina **tutto il contenuto** della cartella `jarvis-ios` (non la cartella stessa) → **Commit changes**.
3. Controlla che ci sia il file `.github/workflows/build.yml`. Se manca (Windows a volte nasconde le cartelle che iniziano con il punto):
   **Add file → Create new file**, scrivi come nome `.github/workflows/build.yml`, incolla il contenuto del file e salva.

## 2. Compilare

1. Scheda **Actions** del repository → il flusso **Build IPA** parte da solo a ogni modifica (oppure **Run workflow**).
2. Aspetta 5–10 minuti fino alla spunta verde.
3. Apri l'esecuzione → in fondo, **Artifacts** → scarica **Jarvis-ipa** → estrai lo zip: dentro c'è `Jarvis.ipa`.

Se c'è una croce rossa: apri il passaggio fallito, copia le ultime righe dell'errore e mandale a Claude.

## 3. Installare dal PC

1. Installa **iTunes dal sito Apple** (non dal Microsoft Store) e **Sideloadly** (sideloadly.io).
2. Collega l'iPhone con il cavo, apri Sideloadly, trascina `Jarvis.ipa`, inserisci il tuo Apple ID → **Start**.
3. Sull'iPhone:
   - Impostazioni → Privacy e sicurezza → **Modalità sviluppatore** → attiva (l'iPhone si riavvia);
   - Impostazioni → Generali → **VPN e gestione dispositivi** → il tuo Apple ID → **Autorizza**.

## 4. Provare

1. Apri Jarvis: nella Diagnostica "App nativa" e "Condivisione col widget" devono essere verdi.
2. Scrivi un testo → **Invia al widget**.
3. Aggiungi il widget Jarvis alla Home (tieni premuto → Modifica → Aggiungi widget → Jarvis): deve mostrare il tuo testo.
4. **Notifica tra 10 secondi** → consenti le notifiche → deve arrivare.

Manda a Claude uno screenshot della Diagnostica e dimmi cosa ha funzionato.

## Rinnovo settimanale

Con un Apple ID gratuito l'app scade dopo 7 giorni: ricollega l'iPhone, trascina di nuovo lo stesso `Jarvis.ipa` in Sideloadly e premi Start. **Non cancellare l'app**, altrimenti perdi i dati.
