local _, FLT = ..., Essential
-- the beasts Petopia knows for a rank that HunterPets.lua (from 03.10.) lacks (HunterPetTames.lua PET_TEACHERS_EXTRA,
-- 6.2.14, user 21.11.: "wo ich ein pet finde mit z.B. demoralizing screech rank 1"): added to the ranks once as this addon loads, so the
-- ability list, the family pages, the search and the pet alerts all know them
do
  local extra = FLT.PET_TEACHERS_EXTRA
  for _, a in ipairs(extra and FLT.PET_ABILITIES or {}) do
    local byRank = extra[a.name]
    for _, r in ipairs(byRank and a.ranks or {}) do
      local more = byRank[r.rank]
      if more and #more > 0 then
        r.learnFrom = r.learnFrom or {}
        for _, b in ipairs(more) do r.learnFrom[#r.learnFrom + 1] = b end
      end
    end
  end
end
