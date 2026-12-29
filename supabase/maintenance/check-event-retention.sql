-- Authorized operator review only. Aggregate counts remain private.
begin read only;
select now() as checked_at,
  (select count(*) from economy.walkingday_proofs where image is not null) as images,
  (select count(*) from economy.walkingday_contacts) as contacts,
  (select count(*) from economy.walkingday_sns) as submissions,
  (select count(*) from economy.walkingday_winners) as winners;
commit;
