do $migration$
declare
  definition text := pg_get_functiondef('public.fb_read(text,jsonb)'::regprocedure);
  old_title constant text := 'select c.id,other.name,d.title,c.updated_at';
  new_title constant text := 'select c.id,other.name,donation.title,c.updated_at';
  old_join constant text := 'join public.food_donations d on d.id=c.donation_id where self.user_id=p.id';
  new_join constant text := 'join public.food_donations donation on donation.id=c.donation_id where self.user_id=p.id';
begin
  if strpos(definition, new_title) > 0 and strpos(definition, new_join) > 0 then
    return;
  end if;
  if strpos(definition, old_title) = 0 or strpos(definition, old_join) = 0 then
    raise exception 'FoodBridge inbox function differs from the expected definition';
  end if;

  execute replace(replace(definition, old_title, new_title), old_join, new_join);
end
$migration$;
