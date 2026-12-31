# Jarvis per iPhone

App personale: agenda, note, finanze, palestra, alimentazione, archivio e altro. L'interfaccia è una pagina HTML (`web/index.html`) dentro un'app nativa. I dati restano solo sul telefono.

## Installare o aggiornare

Servono un PC con [Sideloadly](https://sideloadly.io) e un Apple ID, anche gratuito.

1. In Jarvis, se lo hai già: **Impostazioni → Crea il backup** e salva il file fuori dall'app.
2. Collega l'iPhone al PC, apri Sideloadly e trascina dentro `Jarvis.ipa`.
3. Usa **lo stesso Apple ID** della volta prima e premi **Start**.
4. **Non cancellare l'app che hai già:** quella nuova si installa sopra e ritrova i dati.

La prima volta attiva anche Impostazioni → Privacy e sicurezza → **Modalità sviluppatore**, e autorizza il tuo Apple ID in Impostazioni → Generali → **VPN e gestione dispositivi**.

Se Sideloadly dà un errore sui permessi, usa `Jarvis-senza-Salute.ipa`: è la stessa app senza il collegamento a Salute.

Con un Apple ID gratuito l'app scade dopo 7 giorni: ripeti i passi 2 e 3.

## Compilare

Ogni modifica a `main` avvia **Actions → Build IPA**. Alla fine, in fondo alla pagina dell'esecuzione, c'è **Jarvis-ipa** con i due file.

`web/index.html` è generato: non va modificato a mano.
