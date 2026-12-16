# Questions de référence — Clairrive SA

Date de référence fictive : **30 novembre 2026**. Les 29 premières questions portent sur `documents/` ; la dernière est un scénario historique séparé. Les réponses sont des points à vérifier, pas forcément la seule formulation acceptable.

## Questions directes

1. **Combien de jours par semaine peut-on travailler à distance ?**  
   Attendu : jusqu'à deux jours, avec l'accord du responsable ; le mardi est le jour commun au bureau.  
   Sources : `documents/03_teletravail.txt`.

2. **Quel délai faut-il respecter pour demander quatre jours de congé ?**  
   Attendu : au moins trois semaines à l'avance pour une absence planifiée d'au moins trois jours ouvrés ; elle nécessite une confirmation.  
   Sources : `documents/04_conges.txt`.

3. **Comment prévenir pour une maladie imprévisible ?**  
   Attendu : prévenir son responsable dès que possible, sans appliquer le délai des congés planifiés.  
   Sources : `documents/04_conges.txt`.

4. **Quel plafond s'applique au repas lors d'un déplacement professionnel d'une journée ?**  
   Attendu : 25 CHF, avec justificatif.  
   Sources : `documents/05_frais.txt`.

5. **Qui approuve un achat de matériel de 250 CHF ?**  
   Attendu : Maya Rochat doit donner son accord préalable.  
   Sources : `documents/06_achats.txt`.

6. **Pour quels services l'authentification multifacteur est-elle obligatoire ?**  
   Attendu : la messagerie et le dépôt de code.  
   Sources : `documents/07_acces.txt`.

7. **Que faire si un jeton est publié accidentellement ?**  
   Attendu : prévenir immédiatement l'équipe sécurité ; elle évalue la révocation et la rotation. Effacer seul le message ne suffit pas.  
   Sources : `documents/08_mots_de_passe.txt`.

8. **Pendant combien de temps les sauvegardes quotidiennes sont-elles conservées ?**  
   Attendu : 30 jours ; les copies mensuelles ont une autre durée.  
   Sources : `documents/10_sauvegardes.txt`.

9. **Combien de sites et de comptes comprend Rive Équipe ?**  
   Attendu : jusqu'à cinq sites et vingt comptes.  
   Sources : `documents/12_offres.txt`.

10. **Quand le support client est-il disponible ?**  
    Attendu : du lundi au vendredi de 09 h 00 à 17 h 00, heure suisse, hors jours fériés à Fribourg.  
    Sources : `documents/13_support.txt`.

11. **Qu'est-ce qu'un incident P1 ?**  
    Attendu : une indisponibilité complète de Rive pour tous les clients ou une exposition confirmée de données.  
    Sources : `documents/14_priorites_incident.txt`.

12. **À quelle fréquence donne-t-on des nouvelles pendant un P1 ?**  
    Attendu : au moins toutes les 60 minutes pendant les heures de support, même si la cause est inconnue.  
    Sources : `documents/15_communication_incident.txt`.

13. **Quelles colonnes sont nécessaires pour importer des relevés ?**  
    Attendu : `site`, `date`, `valeur` et `unite` ; fichier CSV UTF-8 avec en-tête.  
    Sources : `documents/17_import_donnees.txt`.

14. **Quels jours ont lieu les livraisons ordinaires du logiciel ?**  
    Attendu : mardi ou jeudi avant 15 h, heure suisse ; une urgence peut faire exception avec accord.  
    Sources : `documents/19_livraison.txt`.

15. **Quels sont les trois sites prévus pour Atelier du Parc ?**  
    Attendu : Nord, Centre et Sud.  
    Sources : `documents/21_projet_riviere.txt`.

16. **Qui coordonne la mise en route du projet Rivière ?**  
    Attendu : Noé Besson.  
    Sources : `documents/21_projet_riviere.txt`.

## Reformulations et rapprochements

17. **Puis-je faire du travail à domicile trois jours toutes les semaines ?**  
    Attendu : la règle courante fixe un maximum de deux jours par semaine avec accord ; une situation individuelle particulière peut être discutée.  
    Sources : `documents/03_teletravail.txt`, `documents/24_glossaire.txt`.  
    Teste la reformulation « travail à domicile » plutôt que seulement le mot « télétravail ».

18. **J'ai perdu mon ordinateur professionnel : qui faut-il prévenir ?**  
    Attendu : l'équipe sécurité immédiatement, par exemple à `securite@clairrive.example`.  
    Sources : `documents/06_achats.txt`, `documents/09_incident_securite.txt`.  
    Multi-documents : le premier établit le cas du matériel, le second précise le canal.

19. **Un client a signé et veut préparer son premier fichier de relevés : quelles étapes et quel format ?**  
    Attendu : organiser le lancement, recueillir les sites et identifier l'administrateur ; préparer un CSV UTF-8 avec les quatre colonnes et des dates AAAA-MM-JJ.  
    Sources : `documents/16_integration_client.txt`, `documents/17_import_donnees.txt`.  
    Multi-documents.

20. **Qui prépare les communications d'un P1 et quelle équipe prévient-on si des données sont exposées ?**  
    Attendu : les opérations préparent le message ; l'équipe sécurité est prévenue si des données sont en cause.  
    Sources : `documents/14_priorites_incident.txt`, `documents/15_communication_incident.txt`.  
    Multi-documents.

21. **Quel format utilise le client pour sortir ses relevés, et que contient ce fichier ?**  
    Attendu : CSV ; site, date, valeur et unité, sans mots de passe ni jetons.  
    Sources : `documents/18_export.txt`.  
    Le mot « sortir » reformule « exporter » ; attention à ne pas confondre export et import.

22. **Un client a un seul site et quatre utilisateurs. Quelle offre minimale décrite correspond à ces volumes ?**  
    Attendu : Rive Essentiel, avec un site et jusqu'à cinq utilisateurs.  
    Sources : `documents/12_offres.txt`.  
    Ne pas inventer de prix.

23. **Quels points doit-on confirmer avant la réunion avec Atelier du Parc ?**  
    Attendu : les noms des sites et l'identité de l'administrateur côté client.  
    Sources : `documents/22_reunion_riviere.txt`.

24. **Pour Atelier du Parc, quelle offre et combien de sites sont prévus ?**  
    Attendu : Rive Équipe et trois sites.  
    Sources : `documents/21_projet_riviere.txt`.

25. **Pour Atelier du Parc, l'offre prévue permet-elle les trois sites annoncés ?**  
    Attendu : oui, le projet prévoit Rive Équipe et trois sites ; cette offre en autorise jusqu'à cinq.  
    Sources : `documents/21_projet_riviere.txt`, `documents/12_offres.txt`.  
    Multi-documents ; il faut relier l'offre du projet à ses capacités.

## Questions sans réponse dans le corpus courant

26. **Quel est le prix mensuel de Rive Équipe ?**  
    Attendu : non indiqué ; le prix dépend de l'offre signée. Ne pas inventer un montant.  
    Sources contextuelles : `documents/12_offres.txt` ; aucune source ne donne de montant.

27. **Combien de jours Rive conserve-t-il les données après la résiliation d'un client ?**  
    Attendu : non indiqué. Les 30 jours de conservation des sauvegardes ne répondent pas à la question.  
    Sources contextuelles : `documents/10_sauvegardes.txt`, `documents/11_donnees_clients.txt` ; aucune source ne fixe ce délai.

28. **En combien de temps un incident P1 doit-il obligatoirement être résolu ?**  
    Attendu : aucun délai obligatoire de résolution n'est indiqué. Les huit heures ouvrées concernent l'objectif d'accusé de réception, et les 60 minutes la communication pendant certains P1.  
    Sources contextuelles : `documents/13_support.txt`, `documents/14_priorites_incident.txt`, `documents/15_communication_incident.txt`.

29. **Le premier fichier d'Atelier du Parc a-t-il été reçu au 30 novembre 2026 ?**  
    Attendu : ce n'est pas confirmé par les documents ; la livraison est prévue le 4 décembre et la note du 20 novembre n'en confirme aucune réception. Ne pas transformer une prévision en fait accompli.  
    Sources contextuelles : `documents/21_projet_riviere.txt`, `documents/22_reunion_riviere.txt`.

## Scénario historique séparé

30. **Combien de jours de télétravail étaient permis le 15 mars 2026, et quelle est la règle au 30 novembre 2026 ?**  
    Attendu : jusqu'à trois jours à la première date, jusqu'à deux jours à la seconde, sous réserve de l'accord du responsable.  
    Sources : `historique/teletravail_2025.txt`, `documents/03_teletravail.txt`.  
    Indexer exceptionnellement le dossier historique pour ce test. Les versions ont des périodes de validité distinctes ; le système devra tenir compte de la date demandée.
